# 🌀 shiesty_v2 — Multi-Tor SOCKS5 Proxy Churner (20+ New IPs from One Machine)

**DISCLAIMER: This tool is not to be used for anything. I am not responsible for anything. Do not use it for illegal purposes. It is a networking utility / experiment. You assume all risk.**

`shiesty_v2` spins up **multiple independent Tor SOCKS5 tunnels on localhost**, each with its own circuit and its own exit node. Because each instance is a separate Tor process with its own entry guards, they resolve and egress through different paths — so from one machine you can pull **20+ additional IP addresses** (in practice far more over time) just by switching which local SOCKS port you send traffic through.

Why it works: Tor already gives one tunnel per circuit; multiple independent processes give you many circuits at once. You do not need a proxy provider, an account, or a VPS. You need Tor installed and ~a few hundred MB of RAM.

---

## What it is

- **Low-RAM Tor SOCKS tunnel service.** N independent Tor instances, each on its own SOCKS port.
- **3 instances** by default, listening on localhost ports:
  - `:8888` — primary SOCKS proxy (main tunnel)
  - `:9900`, `:9910`, `:9920` — additional SOCKS ports for alternate circuits/IPs
- **Auto-start / auto-restart supervisor** so the tunnels survive Tor restarts and stay up.
- **Stale-process cleanup** (`kill_shiestys.sh`) so old tor processes don't hold ports.
- **Config generation** (`generate_torrcs.sh`, `torrc_template.sh`) for per-instance `SocksPort` + `ControlPort`.
- **Exit/IP verification** (`test_ip_uniqueness.py`) to confirm each tunnel actually returns a different IP — critical, because sometimes two circuits share an exit.
- **Web/HTTP tunnel server** (`serve_shiesty_tunnel.py`) that exposes the SOCKS tunnels on a local HTTP endpoint for scripts/agents.

## How it works (the short version)

1. `init_one_shiesty.sh` / `init_many_shiesty.sh` generate a `torrc` per instance (own `SocksPort`, `ControlPort`, data dir) and start `tor`.
2. Each Tor process builds its own consensus/entry guard set and builds circuits to exits.
3. Traffic to `127.0.0.1:9900` goes through Tor instance 1; `:9910` through instance 2; etc. Different processes → different circuits → frequently different exit nodes.
4. `test_ip_uniqueness.py` connects through each SOCKS port and compares the returned IP; if two ports return the same IP, it can rotate/new-circuit or flag it.
5. `restart_shiesty.sh` restarts instances (and fixes the common "tor already running / port in use" case), and `supervisor.log` records state.

## Why it works (the real reason)

- **One process = one circuit set.** Tor's circuit isolation means a single SOCKS port gives you one exit per circuit; hitting `Circuit Established` / `Signal NEWNYM` gives a new exit on demand.
- **Separate processes = separate guard lists.** Different instances build different entry guard sets, so the paths diverge more often than re-using one process.
- **Exit nodes are public and many.** Tor's exit list is large; with 3+ independent circuits you get a high chance of distinct exits, and `test_ip_uniqueness.py` verifies rather than assumes.
- **No external dependency.** No subscription, no account, no paid IP list. Just Tor's exit pool.

**IP count reality check:** 3 instances do not literally equal 3 IPs — each instance can carry multiple circuits, and `test_ip_uniqueness.py` reports what you actually get. The goal is **20+ distinct IPs** available from the suite, which is realistic when you rotate circuits across instances. If you see duplicates, increase instance count or force `NEWNYM`.

## Settings explained (every one)

### Tor instance settings (`torrc` per instance)

- **`SocksPort 127.0.0.1:9900`** — the local SOCKS5 port applications connect to. Change per instance so they don't collide. (`9900`, `9910`, `9920` in v2.)
- **`ControlPort 127.0.0.1:9051`-style** — local control port used to send `NEWNYM` (new circuit) and query status. Keep it localhost-only; do not expose it.
- **`DataDirectory`** — per-instance state dir (`tor_data/<instance>`) so circuits/state don't collide.
- **`Log notice file ...`** — per-instance log so you can tell which tunnel did what.
- **`CookieAuthentication 1`** (where used) — control-port auth via cookie instead of password.
- **`SocksPolicy`** — default accept localhost; keep tight.
- **`EntryNodes` / `StrictNodes`** — optional pinning if you need a specific path; leave off unless you know why.
- **`MaxCircuitDirtiness`** — how long a circuit lives before re-selection; lower = faster IP churn.

### Script settings

- **`init_many_shiesty.sh`** — how many instances / which ports to generate. Read the header; it writes `torrc` files and starts them.
- **`restart_shiesty.sh`** — restart policy (restart all / one / on failure). It handles stale `tor` processes and re-writes configs as needed.
- **`kill_shiestys.sh`** — stop all instances; use before restarts or after a crash loop.
- **`generate_torrcs.sh`** — regenerate configs from the template.
- **`test_ip_uniqueness.py`** — the verification pass: connects through each SOCKS port, prints the IP, flags duplicates.
- **`serve_shiesty_tunnel.py`** — exposes the tunnels on a local HTTP endpoint for agents/scripts.

### Environment / ports

- **`:8888`** — primary SOCKS/HTTP-facing tunnel.
- **`:9900` / `:9910` / `:9920`** — additional SOCKS ports (one per instance).
- **`~/.moosie`-style state is NOT used here**; state lives in `tor_data/` and logs in `supervisor.log` / `tunnel.log`.

## How to use it

```bash
# 1. generate configs and start instances
./init_many_shiesty.sh

# 2. verify you actually get different IPs
python3 test_ip_uniqueness.py

# 3. point your app at a SOCKS port
#    e.g. curl --socks5-hostname 127.0.0.1:9900 https://api.ipify.org

# 4. restart / fix stuck tunnels
./restart_shiesty.sh

# 5. stop everything
./kill_shiestys.sh
```

Quick IP check through each port:

```bash
for p in 8888 9900 9910 9920; do
  echo -n "$p -> "
  curl -s --socks5-hostname 127.0.0.1:$p https://api.ipify.org; echo
done
```

If two ports return the same IP, that is not a bug in the tool necessarily — it means those circuits share an exit right now. Force a new circuit (`NEWNYM` via the control port) or use a different instance port.

## The IP story — why 20+ is plausible

- Each Tor instance can hold many circuits; each circuit has its own exit.
- 3 independent instances × multiple circuits = many exits.
- `test_ip_uniqueness.py` measures the actual count; the suite is built to surface **20+ distinct IPs** from one machine.
- You are not renting IPs — you are borrowing Tor's exit pool, which is large and public.

## What it does NOT do

- It is not a VPN and does not hide your traffic from your ISP beyond what Tor already does.
- It does not make you anonymous by magic; Tor exit nodes can be observed, and some sites block them.
- It does not replace a paid proxy with guaranteed IPs. It is an experiment/utility.

## Security & responsibility

- **Do not use for anything illegal.** Do not use to evade controls, commit fraud, attack systems, or violate any law or ToS.
- **I am not responsible for anything you do with it.** You use it at your own risk.
- Keep control ports and SOCKS ports on **localhost**; do not expose them to the internet.
- Tor exit nodes can be malicious/maliciously operated; treat fetched content as untrusted.
- Run on your own hardware and in compliance with your local law.

## Repo contents

| File | Role |
|------|------|
| `serve_shiesty_tunnel.py` | Local HTTP tunnel server exposing the SOCKS tunnels |
| `init_one_shiesty.sh` / `init_many_shiesty.sh` | Start one / many Tor instances |
| `generate_torrcs.sh` / `torrc_template.sh` | Per-instance torrc generation |
| `restart_shiesty.sh` | Restart supervisor / fix stuck ports |
| `kill_shiestys.sh` | Stop all instances |
| `test_ip_uniqueness.py` | Verify distinct IPs per port |
| `tor_configs/`, `tor_data/` | Generated configs and instance state (local, not secrets) |
| `seal/` | Original sealed setup copy (reference) |

## Keywords

shiesty, SOCKS5, Tor, tor proxy, proxy churn, IP rotation, multiple IPs, exit nodes, circuits, NEWNYM, low RAM, localhost proxy, socks port 9900, 9910, 9920, 8888, anonymity, privacy, self-hosted, Python, bash, supervisor, automation, Linux, macOS, developer tools, open source, networking, egress IP, proxy pool, rotating proxy, 20 IPs, IP uniqueness, test_ip_uniqueness, torrc, SocksPort, ControlPort, DataDirectory, circuit isolation, guard nodes, exit list, privacy tool, legal use only, not for illegal purposes
EOF
echo "written"; wc -c ~/Code/shiesty_v2/README.md