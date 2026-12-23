"""High-speed, low-RAM async Tor tunnel server with per-request stream isolation."""
import asyncio
import gc
import json
import os
import random
import re
import signal
import ssl
import time
import traceback
import uuid
from collections import OrderedDict, defaultdict, deque

import aiohttp
from aiohttp import web
from aiohttp_socks import ProxyConnector

from constants import (
    CONNECTOR_LIMIT,
    CONNECTOR_LIMIT_PER_HOST,
    CONNECT_TIMEOUT,
    INSTANCE_COOLDOWN_SEC,
    INSTANCE_FAIL_THRESHOLD,
    MAX_CONCURRENT,
    MAX_PER_INSTANCE,
    MAX_THUNDERSLEEP,
    MAX_TRACKED_IPS,
    PREWARM_ENABLED,
    PREWARM_INTERVAL,
    PREWARM_URL,
    SERVER_HOST,
    SERVER_PORT,
    SOCK_READ_TIMEOUT,
    TOR_PASSWORD,
    TOR_PORTS_JSON,
    TOTAL_TIMEOUT,
    VERBOSE,
)

SEMAPHORES = {}
GLOBAL_SEM = None
INSTANCES = []
PREWARM_TASK = None

# Per-instance health tracking for fast failover when a Tor daemon restarts.
INSTANCE_FAILS = defaultdict(int)
INSTANCE_COOLDOWN_UNTIL = defaultdict(float)

stats = {
    "total": 0,
    "success": 0,
    "failed": 0,
    "retries": 0,
    "bytes": 0,
    # Bounded OrderedDict prevents unbounded RAM growth over long-running sessions.
    "ips": OrderedDict(),
    "recent_ips": deque(maxlen=200),
    "port_usage": defaultdict(int),
    "start": time.time(),
}
stats_lock = None

# Skip loading system CA certs because verification is disabled for speed.
ssl_ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
ssl_ctx.check_hostname = False
ssl_ctx.verify_mode = ssl.CERT_NONE

# Shared no-op cookie jar avoids allocating and retaining a CookieJar per request.
# DummyCookieJar binds to a running loop at construction, so create it lazily per loop.
_DUMMY_JAR = None


def dummy_jar():
    global _DUMMY_JAR
    loop = asyncio.get_running_loop()
    if _DUMMY_JAR is None or getattr(_DUMMY_JAR, "_loop", None) is not loop:
        _DUMMY_JAR = aiohttp.DummyCookieJar(loop=loop)
    return _DUMMY_JAR


# Strip hop-by-hop and framing headers so aiohttp never misframes or crashes on upstream headers.
BLOCKED_HEADERS = {
    "host",
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
    "content-length",
    "content-encoding",
}

CHROME_HEADERS = {
    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.9",
    "Accept-Encoding": "gzip, deflate, br",
    "Connection": "keep-alive",
}

REQUEST_TIMEOUT = aiohttp.ClientTimeout(
    total=TOTAL_TIMEOUT,
    connect=CONNECT_TIMEOUT,
    sock_read=SOCK_READ_TIMEOUT,
)


def load_instances():
    """Load Tor SOCKS/control port pairs from the central JSON registry."""
    path = os.path.expanduser(TOR_PORTS_JSON)
    with open(path) as f:
        data = json.load(f)
    return [{"socks": d["socks_port"], "control": d["control_port"]} for d in data]


def pick_instance(exclude=None):
    """Pick a healthy Tor instance uniformly at random, avoiding excluded/cooled-down ports."""
    now = time.monotonic()
    candidates = [
        inst for inst in INSTANCES
        if (not exclude or inst["socks"] not in exclude)
        and INSTANCE_COOLDOWN_UNTIL[inst["socks"]] <= now
    ]
    if not candidates and exclude:
        candidates = [inst for inst in INSTANCES if inst["socks"] not in exclude]
    if not candidates:
        candidates = INSTANCES
    return random.choice(candidates)


def _mark_instance_success(socks):
    INSTANCE_FAILS[socks] = 0
    INSTANCE_COOLDOWN_UNTIL[socks] = 0.0


def _mark_instance_failure(socks):
    INSTANCE_FAILS[socks] += 1
    if INSTANCE_FAILS[socks] >= INSTANCE_FAIL_THRESHOLD:
        INSTANCE_COOLDOWN_UNTIL[socks] = time.monotonic() + INSTANCE_COOLDOWN_SEC


async def record_success(ip, port, size):
    """Record completed request metrics and bounded unique exit IPs."""
    stats["total"] += 1
    stats["success"] += 1
    stats["bytes"] += size
    stats["port_usage"][port] += 1
    if ip:
        async with stats_lock:
            if ip in stats["ips"]:
                stats["ips"].move_to_end(ip)
            else:
                stats["ips"][ip] = None
                if len(stats["ips"]) > MAX_TRACKED_IPS:
                    stats["ips"].popitem(last=False)
            stats["recent_ips"].append(ip)


def record_failure():
    """Record a permanently failed request after retries."""
    stats["total"] += 1
    stats["failed"] += 1


def record_retry():
    """Record a retry attempt."""
    stats["retries"] += 1


async def get_stats():
    """Return a thread-safe snapshot of tunnel throughput and IP diversity."""
    async with stats_lock:
        unique_total = len(stats["ips"])
        unique_recent = len(set(stats["recent_ips"]))
    now_wall = time.time()
    now_mono = time.monotonic()
    elapsed = max(now_wall - stats["start"], 1)
    healthy = sum(1 for inst in INSTANCES if INSTANCE_COOLDOWN_UNTIL[inst["socks"]] <= now_mono)

    return {
        "status": "ok",
        "pid": os.getpid(),
        "uptime_s": int(elapsed),
        "instances_configured": len(INSTANCES),
        "instances_healthy": healthy,
        "total": stats["total"],
        "success": stats["success"],
        "failed": stats["failed"],
        "unique_ips_tracked": unique_total,
        "unique_ips_recent_200": unique_recent,
        "diversity_recent_%": f"{unique_recent / max(min(stats['total'], 200), 1) * 100:.1f}",
        "success_rate_%": f"{stats['success'] / max(stats['total'], 1) * 100:.1f}",
        "req_per_sec": f"{stats['total'] / elapsed:.2f}",
        "retries": stats["retries"],
        "bytes": stats["bytes"],
        "top_ports": dict(sorted(stats["port_usage"].items(), key=lambda x: x[1], reverse=True)[:5]),
    }


async def do_request(method, url, headers, body, inst, ip_check):
    """Execute one isolated HTTPS/HTTP request through a specific Tor SOCKS5 port."""
    start = time.time()
    socks = inst["socks"]
    # Unique SOCKS5 username forces IsolateSOCKSAuth to assign a fresh circuit.
    username = f"req_{uuid.uuid4().hex}"
    # Use 127.0.0.1 explicitly to avoid macOS IPv6 ::1 fallback delays on localhost.
    proxy = f"socks5://{username}:{TOR_PASSWORD}@127.0.0.1:{socks}"

    connector = None
    session = None
    try:
        connector = ProxyConnector.from_url(
            proxy,
            rdns=True,
            limit=CONNECTOR_LIMIT,
            limit_per_host=CONNECTOR_LIMIT_PER_HOST,
            force_close=True,
            enable_cleanup_closed=False,
            ssl=ssl_ctx,
        )

        session = aiohttp.ClientSession(
            connector=connector,
            connector_owner=True,
            cookie_jar=dummy_jar(),
            timeout=REQUEST_TIMEOUT,
            trust_env=False,
        )

        async with session.request(
            method,
            url,
            headers=headers,
            data=body,
            allow_redirects=True,
            max_redirects=5,
        ) as resp:
            # C-level one-shot read avoids Python per-chunk async iterator overhead.
            content = await resp.read()
            if not content and method != "HEAD" and resp.status not in (204, 304):
                print(f"EMPTY {socks} status={resp.status}")
                _mark_instance_failure(socks)
                return None

            ip = None
            if ip_check and content:
                txt = content.decode(errors="ignore")
                m = re.search(r"\b\d{1,3}(\.\d{1,3}){3}\b", txt)
                ip = m.group(0) if m else None

            _mark_instance_success(socks)
            lat = time.time() - start
            print(f"OK {resp.status} {socks} {lat:.2f}s {len(content)}B")

            return {
                "status": resp.status,
                "content": content,
                "headers": dict(resp.headers),
                "ip": ip,
                "port": socks,
                "latency": lat,
            }
    except asyncio.TimeoutError:
        _mark_instance_failure(socks)
        print(f"TIMEOUT {socks} {time.time() - start:.2f}s")
        return None
    except aiohttp.ClientError as e:
        _mark_instance_failure(socks)
        print(f"ERROR {socks} {time.time() - start:.2f}s {type(e).__name__}")
        return None
    except Exception as e:
        _mark_instance_failure(socks)
        print(f"CRASH {socks} {time.time() - start:.2f}s {type(e).__name__}")
        if VERBOSE:
            traceback.print_exc()
        return None
    finally:
        # Close inline before releasing semaphores so socket FDs are freed deterministically.
        if session is not None:
            try:
                await asyncio.wait_for(session.close(), timeout=1.0)
            except Exception:
                pass
        elif connector is not None:
            try:
                await asyncio.wait_for(connector.close(), timeout=1.0)
            except Exception:
                pass


async def request_with_retry(method, url, headers, body, ip_check):
    """Retry once on a different fresh Tor instance if the first circuit fails."""
    tried = set()
    for attempt in range(2):
        if attempt:
            record_retry()
            print(f"RETRY #{attempt + 1}")

        inst = pick_instance(exclude=tried)
        tried.add(inst["socks"])
        async with SEMAPHORES[inst["socks"]]:
            result = await do_request(method, url, headers, body, inst, ip_check)
            if result:
                await record_success(result.get("ip"), result["port"], len(result["content"]))
                return result

    record_failure()
    print("ALL RETRIES FAILED")
    return None


async def _prewarm_one(inst):
    """Touch port 443 once so Tor keeps clean preemptive circuits ready."""
    socks = inst["socks"]
    proxy = f"socks5://prewarm_{uuid.uuid4().hex}:{TOR_PASSWORD}@127.0.0.1:{socks}"
    connector = None
    session = None
    try:
        connector = ProxyConnector.from_url(
            proxy,
            rdns=True,
            limit=CONNECTOR_LIMIT,
            limit_per_host=CONNECTOR_LIMIT_PER_HOST,
            force_close=True,
            enable_cleanup_closed=False,
            ssl=ssl_ctx,
        )
        session = aiohttp.ClientSession(
            connector=connector,
            connector_owner=True,
            cookie_jar=dummy_jar(),
            timeout=REQUEST_TIMEOUT,
            trust_env=False,
        )
        async with session.head(PREWARM_URL) as resp:
            await resp.release()
        _mark_instance_success(socks)
    except Exception:
        pass
    finally:
        if session is not None:
            try:
                await asyncio.wait_for(session.close(), timeout=1.0)
            except Exception:
                pass
        elif connector is not None:
            try:
                await asyncio.wait_for(connector.close(), timeout=1.0)
            except Exception:
                pass


async def prewarm_loop():
    """Periodically prewarm all Tor instances and reclaim cyclic SSL/session garbage."""
    while True:
        try:
            if INSTANCES:
                await asyncio.gather(*(_prewarm_one(inst) for inst in INSTANCES), return_exceptions=True)
            # Reclaim cyclic ClientSession/SSL transport references off the hot request path.
            gc.collect(1)
        except asyncio.CancelledError:
            raise
        except Exception as e:
            print(f"PREWARM LOOP ERR: {type(e).__name__}: {e}")
        await asyncio.sleep(PREWARM_INTERVAL)


async def tunnel_handler(request):
    """Forward /tor/{url} through a randomly chosen isolated Tor circuit."""
    try:
        full_path = request.match_info["full_path"]
        target = full_path if full_path.lower().startswith("http") else f"https://{full_path}"
        if request.query_string:
            target += f"?{request.query_string}"

        headers = dict(CHROME_HEADERS)
        for k, v in request.headers.items():
            if k.lower() not in BLOCKED_HEADERS:
                headers[k] = v

        body = await request.read() if request.method in ("POST", "PUT", "PATCH") else None
        ip_check = any(x in target.lower() for x in ("ipify", "icanhazip", "checkip", "ipinfo", "myip", "ip-api"))

        # Apply optional jitter outside GLOBAL_SEM so sleeping never wastes concurrency slots.
        if MAX_THUNDERSLEEP > 0:
            await asyncio.sleep(random.uniform(0, MAX_THUNDERSLEEP))

        async with GLOBAL_SEM:
            result = await request_with_retry(request.method, target, headers, body, ip_check)

        if not result:
            return web.json_response({"error": "Request failed"}, status=502)

        resp_headers = {k: v for k, v in result["headers"].items() if k.lower() not in BLOCKED_HEADERS}
        if result.get("ip"):
            resp_headers["X-Exit-IP"] = result["ip"]
        resp_headers["X-Tor-Port"] = str(result["port"])
        resp_headers["X-Latency"] = f"{result['latency']:.2f}s"

        return web.Response(body=result["content"], status=result["status"], headers=resp_headers)
    except asyncio.CancelledError:
        raise
    except Exception as e:
        print(f"HANDLER CRASH: {type(e).__name__}: {e}")
        if VERBOSE:
            traceback.print_exc()
        return web.json_response({"error": "Internal tunnel error"}, status=502)


async def health_handler(request):
    """Return live tunnel throughput, success rate, and exit-IP diversity metrics."""
    return web.json_response(await get_stats())


async def on_startup(app):
    """Initialize concurrency semaphores and launch the background circuit prewarmer."""
    global GLOBAL_SEM, PREWARM_TASK, stats_lock
    stats_lock = asyncio.Lock()
    GLOBAL_SEM = asyncio.Semaphore(MAX_CONCURRENT)
    for inst in INSTANCES:
        SEMAPHORES[inst["socks"]] = asyncio.Semaphore(MAX_PER_INSTANCE)
    if PREWARM_ENABLED and INSTANCES:
        PREWARM_TASK = asyncio.create_task(prewarm_loop())
    print(f"Tunnel ready: {len(INSTANCES)} Tor instances, pid={os.getpid()}, thunder_sleep={MAX_THUNDERSLEEP}s")


async def on_shutdown(app):
    """Cancel background prewarm cleanly."""
    if PREWARM_TASK:
        PREWARM_TASK.cancel()
        try:
            await PREWARM_TASK
        except asyncio.CancelledError:
            pass


def main():
    """Start the aiohttp tunnel server with uvloop when available."""
    global INSTANCES
    # Ignore SIGHUP so gateway/terminal session restarts never kill the tunnel daemon.
    if hasattr(signal, "SIGHUP"):
        signal.signal(signal.SIGHUP, signal.SIG_IGN)

    try:
        import uvloop
        asyncio.set_event_loop_policy(uvloop.EventLoopPolicy())
        print("uvloop enabled")
    except ImportError:
        pass

    INSTANCES = load_instances()
    app = web.Application()
    app.router.add_route("*", "/tor/{full_path:.*}", tunnel_handler)
    app.router.add_get("/health", health_handler)
    app.on_startup.append(on_startup)
    app.on_shutdown.append(on_shutdown)

    # 1024 backlog is ample for 3 Tor instances and avoids oversized kernel socket tables.
    web.run_app(app, host=SERVER_HOST, port=SERVER_PORT, backlog=1024, reuse_port=True)


if __name__ == "__main__":
    main()
