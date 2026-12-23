#!/bin/bash
# restart_shiesty.sh — kill supervisor + tunnel + ALL tor instances, then restart with self-healing supervision.
# Guarantees no orphaned processes, fresh low-RAM torrcs, synced tor_ports.json,
# session-detached execution (survives gateway restarts), and automatic revival of :8888 & Tor.
# Usage: ./restart_shiesty.sh [--regen] [instances...]   (default: 85 86 87)
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"
LOG="$DIR/tunnel.log"
SUPERVISOR_LOG="$DIR/supervisor.log"
SUPERVISOR_PID_FILE="$DIR/tor_data/supervisor.pid"
TUNNEL_PID_FILE="$DIR/tor_data/tunnel.pid"
TOR="/opt/homebrew/bin/tor"
JSON_FILE="$DIR/tor_data/tor_ports.json"
REGEN=false
SUPERVISE_MODE=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --regen) REGEN=true; shift ;;
    --supervise) SUPERVISE_MODE=true; shift ;;
    *) break ;;
  esac
done

INSTANCE_NUMS=(${@:-85 86 87})

source ./log.sh 2>/dev/null || {
  info() { echo "[restart] $1"; }
  success() { echo "[restart] OK: $1"; }
  error() { echo "[restart] ERR: $1"; }
  warning() { echo "[restart] WARN: $1"; }
}

# Raise open-file limit so macOS default 256 FDs never starves concurrent Tor/SSL sockets.
ulimit -n 4096 2>/dev/null || true

# ── SUPERVISOR MODE (runs detached in its own session) ──────────
if [ "$SUPERVISE_MODE" = true ]; then
  trap 'exit 0' TERM INT
  echo $$ > "$SUPERVISOR_PID_FILE"
  TUNNEL_PID=""
  FAIL_STREAK=0

  start_tunnel() {
    python3 "$DIR/serve_shiesty_tunnel.py" >> "$LOG" 2>&1 &
    TUNNEL_PID=$!
    echo "$TUNNEL_PID" > "$TUNNEL_PID_FILE"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [supervisor] launched tunnel pid=$TUNNEL_PID" >> "$SUPERVISOR_LOG"
  }

  # Attach to existing healthy tunnel if already running, otherwise start one.
  EXISTING_PID=$(lsof -ti :8888 2>/dev/null | head -1)
  if [ -n "$EXISTING_PID" ]; then
    TUNNEL_PID="$EXISTING_PID"
    echo "$TUNNEL_PID" > "$TUNNEL_PID_FILE"
  else
    start_tunnel
  fi

  while true; do
    sleep 5

    # 1. Self-heal any dead Tor instance without touching healthy ones.
    for n in "${INSTANCE_NUMS[@]}"; do
      socks_port=$((9050 + n * 10))
      torrc="$DIR/tor_configs/torrc$n"
      data="$DIR/tor_data/tor$n"
      if ! lsof -nP -iTCP:"$socks_port" -sTCP:LISTEN >/dev/null 2>&1; then
        if ! pgrep -f "$torrc" >/dev/null 2>&1; then
          mkdir -p "$data" && chmod 700 "$data"
          "$TOR" -f "$torrc" >> "$data/tor.log" 2>&1 &
          echo "[$(date '+%Y-%m-%d %H:%M:%S')] [supervisor] revived tor$n (port $socks_port, pid $!)" >> "$SUPERVISOR_LOG"
        fi
      fi
    done

    # 2. Self-heal :8888 tunnel if process died or stopped responding.
    ALIVE=false
    if [ -n "$TUNNEL_PID" ] && kill -0 "$TUNNEL_PID" 2>/dev/null; then
      if curl -s -o /dev/null --max-time 3 http://127.0.0.1:8888/health; then
        ALIVE=true
        FAIL_STREAK=0
      else
        FAIL_STREAK=$((FAIL_STREAK + 1))
        # Require 3 consecutive failed health checks (15s) before killing a wedged tunnel.
        if [ "$FAIL_STREAK" -lt 3 ]; then
          ALIVE=true
        else
          echo "[$(date '+%Y-%m-%d %H:%M:%S')] [supervisor] tunnel pid=$TUNNEL_PID unresponsive 3x; restarting" >> "$SUPERVISOR_LOG"
          kill -9 "$TUNNEL_PID" 2>/dev/null || true
          FAIL_STREAK=0
        fi
      fi
    fi

    if [ "$ALIVE" = false ]; then
      # Clear any stray listener on :8888 before relaunching.
      STRAY=$(lsof -ti :8888 2>/dev/null)
      [ -n "$STRAY" ] && kill -9 $STRAY 2>/dev/null || true
      start_tunnel
      sleep 2
    fi
  done
  exit 0
fi

# ── 1. KILL old supervisor (prevents auto-revive race) ─────────
if [ -f "$SUPERVISOR_PID_FILE" ]; then
  OLD_SUP=$(cat "$SUPERVISOR_PID_FILE" 2>/dev/null)
  if [ -n "$OLD_SUP" ] && kill -0 "$OLD_SUP" 2>/dev/null; then
    kill "$OLD_SUP" 2>/dev/null
    sleep 1
    kill -9 "$OLD_SUP" 2>/dev/null || true
  fi
  rm -f "$SUPERVISOR_PID_FILE"
fi
pkrep_sup=$(pgrep -f "restart_shiesty.sh --supervise" 2>/dev/null || true)
[ -n "$pkrep_sup" ] && kill -9 $pkrep_sup 2>/dev/null || true

# ── 2. KILL tunnel ─────────────────────────────────────────────
TUNNEL_PIDS=$(lsof -ti :8888 2>/dev/null)
if [ -n "$TUNNEL_PIDS" ]; then
  kill $TUNNEL_PIDS 2>/dev/null
  sleep 1
  kill -9 $TUNNEL_PIDS 2>/dev/null
  success "tunnel killed"
else
  info "no tunnel running"
fi
rm -f "$TUNNEL_PID_FILE"

# ── 3. KILL all tor instances (no orphans) ─────────────────────
TOR_PIDS=$(pgrep -x tor 2>/dev/null || pgrep -f "tor -f" 2>/dev/null)
if [ -n "$TOR_PIDS" ]; then
  kill $TOR_PIDS 2>/dev/null
  sleep 1
  REMAIN=$(pgrep -x tor 2>/dev/null)
  [ -n "$REMAIN" ] && kill -9 $REMAIN 2>/dev/null
  success "tor killed ($(echo $TOR_PIDS | wc -w | tr -d ' ') processes)"
else
  info "no tor processes"
fi

# ── 4. ENSURE torrcs + START tor instances (session-detached) ──
mkdir -p "$DIR/tor_data" "$DIR/tor_configs"
for n in "${INSTANCE_NUMS[@]}"; do
  socks_port=$((9050 + n * 10))
  torrc="$DIR/tor_configs/torrc$n"
  data="$DIR/tor_data/tor$n"
  if [ "$REGEN" = true ] || [ ! -f "$torrc" ]; then
    ./generate_torrcs.sh --port "$socks_port" || { error "failed generating torrc$n"; continue; }
  fi
  [ -f "$torrc" ] || { error "torrc$n missing"; continue; }
  mkdir -p "$data"
  chmod 700 "$data"
  python3 - "$TOR" "$torrc" "$data/tor.log" << 'PYEOF'
import subprocess, sys
tor_bin, torrc_path, log_path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(log_path, "ab") as log_f, open("/dev/null", "rb") as devnull:
    p = subprocess.Popen(
        [tor_bin, "-f", torrc_path],
        stdin=devnull, stdout=log_f, stderr=subprocess.STDOUT,
        start_new_session=True, close_fds=True,
    )
    print(p.pid)
PYEOF
  info "tor$n started (detached)"
done

# ── 5. SYNC tor_data/tor_ports.json to active instances ────────
if command -v jq >/dev/null 2>&1; then
  tmp_json=$(mktemp)
  echo "[]" > "$tmp_json"
  for n in "${INSTANCE_NUMS[@]}"; do
    socks_port=$((9050 + n * 10))
    ctrl_port=$((socks_port + 1))
    entry=$(jq -n --arg port "$socks_port" --arg ctrl "$ctrl_port" --arg inst "$n" \
      --arg data_dir "./tor_data/tor$n" --arg torrc "$DIR/tor_configs/torrc$n" \
      '{socks_port: ($port|tonumber), control_port: ($ctrl|tonumber), instance: ($inst|tonumber), data_dir: $data_dir, torrc: $torrc, pid: null}')
    tmp_step=$(mktemp)
    jq --argjson entry "$entry" '. += [$entry]' "$tmp_json" > "$tmp_step" && mv "$tmp_step" "$tmp_json"
  done
  mv "$tmp_json" "$JSON_FILE"
  success "synced $JSON_FILE (${#INSTANCE_NUMS[@]} instances)"
else
  python3 - "$JSON_FILE" "$DIR" "${INSTANCE_NUMS[@]}" << 'PYEOF'
import json, sys
out_path, base_dir, *nums = sys.argv[1:]
entries = []
for n_str in nums:
    n = int(n_str)
    socks = 9050 + n * 10
    entries.append({
        "socks_port": socks,
        "control_port": socks + 1,
        "instance": n,
        "data_dir": f"./tor_data/tor{n}",
        "torrc": f"{base_dir}/tor_configs/torrc{n}",
        "pid": None,
    })
with open(out_path, "w") as f:
    json.dump(entries, f, indent=2)
PYEOF
  success "synced $JSON_FILE (${#INSTANCE_NUMS[@]} instances via python3)"
fi

# Wait for all SocksPorts to listen (85->9900, 86->9910, 87->9920).
socks_ports=()
for n in "${INSTANCE_NUMS[@]}"; do socks_ports+=($((9050 + n * 10))); done

listening=0
for _ in $(seq 1 30); do
  listening=0
  for p in "${socks_ports[@]}"; do
    lsof -nP -iTCP:$p -sTCP:LISTEN >/dev/null 2>&1 && listening=$((listening + 1))
  done
  [ "$listening" -eq "${#socks_ports[@]}" ] && break
  sleep 2
done
success "tor listening: $listening/${#socks_ports[@]}"
[ "$listening" -lt "${#socks_ports[@]}" ] && warning "some tor instances still bootstrapping"

# ── 6. START detached self-healing supervisor (owns :8888 + tor) ─
SUP_PID=$(python3 - "$DIR/restart_shiesty.sh" "$SUPERVISOR_LOG" "${INSTANCE_NUMS[@]}" << 'PYEOF'
import subprocess, sys
script, log_path, *nums = sys.argv[1:]
with open(log_path, "ab") as log_f, open("/dev/null", "rb") as devnull:
    p = subprocess.Popen(
        ["/bin/bash", script, "--supervise", *nums],
        stdin=devnull, stdout=log_f, stderr=subprocess.STDOUT,
        start_new_session=True, close_fds=True,
    )
    print(p.pid)
PYEOF
)
info "supervisor started (detached pid $SUP_PID)"

for _ in $(seq 1 15); do
  curl -s -o /dev/null --max-time 3 http://127.0.0.1:8888/health && break
  sleep 1
done

# ── 7. VERIFY ──────────────────────────────────────────────────
ORPHANS=$(pgrep -x tor 2>/dev/null | wc -l | tr -d ' ')
info "tor process count: $ORPHANS (expected ${#INSTANCE_NUMS[@]})"
curl -s --max-time 10 http://127.0.0.1:8888/health >/dev/null && success "tunnel healthy (supervised)" || error "tunnel not responding"
info "RESTART COMPLETE"
