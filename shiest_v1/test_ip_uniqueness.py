# ip_hammer_ultra_parallel_fixed.py
# ------------------------------------------------------------
#  ULTRA PARALLEL HAMMER v6.1 – FIXED PARALLEL, LOCKED PRINTS, BATCH STATS, NO GARBLED 💥
# ------------------------------------------------------------
import asyncio
import time
from collections import Counter

import aiohttp
from colorama import init, Fore, Style

try:
    from shiesty.constants import *
except:
    from constants import *

init(autoreset=True)

PROXY_SERVER = f"http://{SERVER_HOST}:{SERVER_PORT}"

BANNER = f"""
{Fore.GREEN + Style.BRIGHT}════════════════════════════════════════════════════════════════════════════════
IP HAMMER v6.1 – ULTRA PARALLEL LIVE (LOCKED PRINTS, BATCH % , NO GARBLED 🔥)
════════════════════════════════════════════════════════════════════════════════
Server: {PROXY_SERVER}
Max Concurrent: {MAX_CONCURRENT}
Requests per Batch: {REQUESTS_PER_BATCH}
════════════════════════════════════════════════════════════════════════════════{Style.RESET_ALL}
"""

stats = {
    "successful_requests": 0,
    "failed_requests": 0,
    "timeout_errors": 0,
    "connection_errors": 0,
    "unique_ips": set(),
    "ip_counter": Counter(),
    "total_latency": 0.0,
    "port_usage": Counter(),
    "retry_usage": Counter(),
}

semaphore = asyncio.Semaphore(MAX_CONCURRENT)
print_lock = asyncio.Lock()  # 🔒 NO GARBLED PRINTS IN PARALLEL HELL


async def safe_print(msg: str, end: str = '\n'):
    async with print_lock:
        print(msg, end=end, flush=True)


async def run_batch():
    print(f"\n{Fore.CYAN}Launching {REQUESTS_PER_BATCH:,} requests…{Style.RESET_ALL}")
    batch_start = time.time()

    # BATCH TRACKING – PER BATCH STATS FOR % 💯
    batch_succ = 0
    batch_failed = 0
    batch_timeout_errors = 0
    batch_conn_errors = 0
    batch_ips = set()
    batch_total_latency = 0.0
    batch_port_usage = Counter()
    batch_retry_usage = Counter()

    async def print_live_stats():
        nonlocal batch_succ, batch_failed, batch_ips
        batch_total = batch_succ + batch_failed
        batch_uniq = len(batch_ips)
        uniq_pct = (batch_uniq / batch_succ * 100) if batch_succ else 0
        dup_pct = 100 - uniq_pct
        succ_pct = (batch_succ / batch_total * 100) if batch_total else 0
        fail_pct = 100 - succ_pct
        await safe_print(f"\r{Fore.YELLOW}LIVE: {batch_total:4d}/{REQUESTS_PER_BATCH} | "
                         f"succ:{batch_succ:4d} ({succ_pct:5.1f}%) | "
                         f"uniq:{batch_uniq:4d} ({uniq_pct:5.1f}%) | dup:{dup_pct:5.1f}% | "
                         f"fail:{batch_failed:4d} ({fail_pct:5.1f}%)", end='')

    async def check_ip(request_id: int):
        nonlocal batch_succ, batch_failed, batch_timeout_errors, batch_conn_errors, batch_ips, batch_total_latency, batch_port_usage, batch_retry_usage
        async with semaphore:
            start = time.time()
            services = [
                "https://api.ipify.org?format=text",
                "https://icanhazip.com",
                "https://checkip.amazonaws.com",
                "https://ipinfo.io/ip",
            ]
            svc = services[request_id % len(services)]
            url = f"{PROXY_SERVER}/tor/{svc}"

            try:
                timeout = aiohttp.ClientTimeout(total=REQUEST_TIMEOUT)
                async with aiohttp.ClientSession(timeout=timeout) as session:
                    async with session.get(url) as resp:
                        if resp.status != 200:
                            batch_failed += 1
                            stats["failed_requests"] += 1
                            await print_live_stats()
                            return request_id, None, time.time() - start, f"HTTP_{resp.status}", None, None

                        text = (await resp.text()).strip()
                        ip = resp.headers.get("X-Exit-IP", text)
                        port = resp.headers.get("X-Tor-Port", "unknown")
                        retry = resp.headers.get("X-Retry-Attempt", "1")

                        # UPDATE BATCH + GLOBAL – ATOMIC NONLOCAL 🔥
                        batch_succ += 1
                        stats["successful_requests"] += 1
                        elapsed = time.time() - start
                        batch_total_latency += elapsed
                        stats["total_latency"] += elapsed
                        batch_port_usage[port] += 1
                        stats["port_usage"][port] += 1
                        batch_retry_usage[retry] += 1
                        stats["retry_usage"][retry] += 1

                        was_new_global = ip not in stats["unique_ips"]
                        stats["unique_ips"].add(ip)
                        stats["ip_counter"][ip] += 1
                        batch_ips.add(ip)

                        tag = f"{Fore.GREEN}NEW{Style.RESET_ALL}" if was_new_global else f"{Fore.RED}DUP{Style.RESET_ALL}"
                        await safe_print(f"[{request_id:06d}] {tag} {Fore.CYAN}{ip}{Style.RESET_ALL} → port:{port} retry:{retry} ({elapsed:.2f}s)")

                        await print_live_stats()
                        return request_id, ip, elapsed, "SUCCESS", port, retry

            except asyncio.TimeoutError:
                batch_timeout_errors += 1
                batch_failed += 1
                stats["timeout_errors"] += 1
                stats["failed_requests"] += 1
                await print_live_stats()
                return request_id, None, time.time() - start, "TIMEOUT", None, None
            except aiohttp.ClientConnectionError:
                batch_conn_errors += 1
                batch_failed += 1
                stats["connection_errors"] += 1
                stats["failed_requests"] += 1
                await print_live_stats()
                return request_id, None, time.time() - start, "CONN_ERR", None, None
            except Exception as e:
                batch_failed += 1
                stats["failed_requests"] += 1
                await print_live_stats()
                return request_id, None, time.time() - start, f"ERR:{str(e)[:20]}", None, None

    # FULL PARALLEL LAUNCH – ALL TASKS FIRE NOW 🚀
    tasks = [asyncio.create_task(check_ip(i)) for i in range(REQUESTS_PER_BATCH)]
    results = await asyncio.gather(*tasks, return_exceptions=False)

    # FINAL BATCH STATS – FIXED % , PER BATCH 💪
    elapsed = time.time() - batch_start
    throughput = REQUESTS_PER_BATCH / elapsed if elapsed else 0
    success_rate = (batch_succ / REQUESTS_PER_BATCH) * 100
    batch_uniq = len(batch_ips)
    unique_rate = (batch_uniq / batch_succ * 100) if batch_succ else 0
    dup_rate = 100 - unique_rate
    avg_latency = batch_total_latency / batch_succ if batch_succ else 0

    await safe_print(f"\n\n{Fore.GREEN + Style.BRIGHT}{'═'*80}{Style.RESET_ALL}")  # CLEAR LIVE LINE
    print(f"{Fore.GREEN + Style.BRIGHT}BATCH DONE – FINAL STATS{Style.RESET_ALL}")
    print(f"{Fore.GREEN + Style.BRIGHT}{'═'*80}{Style.RESET_ALL}\n")
    print(f"{Fore.CYAN}Performance:{Style.RESET_ALL}")
    print(f"  Requests      : {REQUESTS_PER_BATCH:,}")
    print(f"  Success       : {batch_succ:,} ({success_rate:.1f}%)")
    print(f"  Failed        : {batch_failed:,}")
    print(f"  Timeouts      : {batch_timeout_errors:,}")
    print(f"  Conn errors   : {batch_conn_errors:,}")
    print(f"  Throughput    : {throughput:.1f} req/s")
    print(f"  Avg latency   : {avg_latency:.2f}s")
    print(f"\n{Fore.MAGENTA}IP Uniqueness (THIS BATCH):{Style.RESET_ALL}")
    print(f"  Unique IPs    : {batch_uniq:,} ({unique_rate:.1f}%)")
    print(f"  Duplicates    : {dup_rate:.1f}%")
    if stats["ip_counter"]:
        print(f"\n{Fore.YELLOW}Top 5 IPs (CUMULATIVE):{Style.RESET_ALL}")
        for ip, cnt in stats["ip_counter"].most_common(5):
            print(f"  {ip} : {cnt}x")
    if stats["port_usage"]:
        print(f"\n{Fore.CYAN}Top ports (CUMULATIVE):{Style.RESET_ALL}")
        for p, c in stats["port_usage"].most_common(5):
            print(f"  {p} : {c}x")
    print(f"{Fore.GREEN + Style.BRIGHT}{'═'*80}{Style.RESET_ALL}\n")


async def main():
    print(BANNER)
    batch = 1
    try:
        while True:
            print(f"{Fore.YELLOW}=== BATCH #{batch} ==={Style.RESET_ALL}")
            await run_batch()
            print(f"{Fore.MAGENTA}Cool-down 30 s…{Style.RESET_ALL}")
            await asyncio.sleep(30)
            batch += 1
    except KeyboardInterrupt:
        print(f"\n\n{Fore.RED}Hammer stopped by user.{Style.RESET_ALL}")


if __name__ == "__main__":
    asyncio.run(main())