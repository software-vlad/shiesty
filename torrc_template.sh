#!/bin/bash
# Generates a low-RAM, low-latency, stream-isolated torrc for Tor 0.4.8.x on macOS.

SOCKS_PORT=""
CONTROL_PORT=""
DATA_DIR=""
PASSWORD_HASH=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --socks-port) SOCKS_PORT="$2"; shift 2 ;;
        --control-port) CONTROL_PORT="$2"; shift 2 ;;
        --data-dir) DATA_DIR="$2"; shift 2 ;;
        --password-hash) PASSWORD_HASH="$2"; shift 2 ;;
        *) echo "ERROR: Unknown option: $1"; exit 1 ;;
    esac
done

[ -z "$SOCKS_PORT" ] && { echo "ERROR: --socks-port required"; exit 1; }
[ -z "$CONTROL_PORT" ] && { echo "ERROR: --control-port required"; exit 1; }
[ -z "$DATA_DIR" ] && { echo "ERROR: --data-dir required"; exit 1; }
[ -z "$PASSWORD_HASH" ] && { echo "ERROR: --password-hash required"; exit 1; }

# RAM & Performance Rationale (Tor 0.4.8.x, 3 instances on 36GB MacBook):
# - MaxMemInQueues 64 MB: Caps Tor's internal OOM cell/buffer queue threshold (default scales up to 40% of host RAM).
# - MaxClientCircuitsPending 64: Bounds in-flight circuit-build state; plenty for MAX_PER_INSTANCE=50.
# - MaxCircuitDirtiness 600: Keep isolated circuits fresh for 10m so IsolateSOCKSAuth reuses a warm circuit instead of rebuilding one per request (the 120s cap forced a cold 12-15s circuit build on every request).
# - NumCPUs 1: Saves 1 worker thread + per-thread OpenSSL/cell-pool arenas per Tor process (3 threads saved).
# - ClientOnly 1: Disables relay/dir-cache descriptor and reachability state.
# - SocksTimeout 30: Reaps half-open/stalled SOCKS streams in 30s instead of 120s.
# - FetchDirInfoEarly 0: Avoids preemptive background directory fetches when idle.
# - UseEntryGuards 1 + LearnCircuitBuildTimeout 1 + 10s/12s timeouts: Preserves 0.6-1.5s latency and 100% exit IP diversity.
cat << EOF
SocksPort 127.0.0.1:$SOCKS_PORT IsolateSOCKSAuth IsolateDestAddr IsolateDestPort IsolateClientAddr IsolateClientProtocol
ControlPort 127.0.0.1:$CONTROL_PORT
DataDirectory $DATA_DIR
HashedControlPassword $PASSWORD_HASH
ClientOnly 1
DNSPort 0
AutomapHostsOnResolve 0
Log notice file $DATA_DIR/tor.log
MaxMemInQueues 64 MB
NewCircuitPeriod 30
MaxCircuitDirtiness 600
CircuitBuildTimeout 10
LearnCircuitBuildTimeout 1
MaxClientCircuitsPending 64
SocksTimeout 30
UseEntryGuards 1
CircuitStreamTimeout 12
EnforceDistinctSubnets 1
PathBiasNoticeRate 0.3
UseMicrodescriptors 1
FetchDirInfoEarly 0
NumCPUs 1
PathsNeededToBuildCircuits 0.50
EOF
