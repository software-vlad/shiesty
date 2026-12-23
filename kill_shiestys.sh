#!/bin/bash
# Stops the supervisor, tunnel server, kills all Tor processes/ports, and wipes tor_data/tor_configs.

source ./log.sh

TOR_DATA_DIR="$(pwd)/tor_data"
TOR_CONFIG_DIR="$(pwd)/tor_configs"
TOR_PORTS_JSON="$TOR_DATA_DIR/tor_ports.json"
SUPERVISOR_PID_FILE="$TOR_DATA_DIR/supervisor.pid"
TOR_COMMAND=$(grep '^TOR_COMMAND = ' constants.py 2>/dev/null | sed -E "s/TOR_COMMAND = ['\"](.*)['\"]/\1/" | head -1)
[ -z "$TOR_COMMAND" ] && TOR_COMMAND="/opt/homebrew/bin/tor"
TUNNEL_PORT=8888
KILL_TUNNEL=1

while [[ $# -gt 0 ]]; do
    case $1 in
        --kill-tunnel=*)
            case "${1#*=}" in
                True|true|1) KILL_TUNNEL=1 ;;
                False|false|0) KILL_TUNNEL=0 ;;
                *) error "Invalid --kill-tunnel value"; exit 1 ;;
            esac
            shift
            ;;
        *) error "Unknown argument: $1"; exit 1 ;;
    esac
done

# Stop supervisor first so it does not revive tunnel or Tor during teardown.
if [ -f "$SUPERVISOR_PID_FILE" ]; then
    SUP_PID=$(cat "$SUPERVISOR_PID_FILE" 2>/dev/null)
    [ -n "$SUP_PID" ] && kill -9 "$SUP_PID" 2>/dev/null
    rm -f "$SUPERVISOR_PID_FILE"
fi
pgrep -f "restart_shiesty.sh --supervise" 2>/dev/null | xargs kill -9 2>/dev/null

if [ "$KILL_TUNNEL" -eq 1 ]; then
    lsof -ti :${TUNNEL_PORT} 2>/dev/null | xargs kill -9 2>/dev/null
    pgrep -f "serve_shiesty_tunnel.py" 2>/dev/null | xargs kill -9 2>/dev/null
    success "Tunnel server cleared (port ${TUNNEL_PORT})"
fi

# Kill Tor processes by binary path and clear any registered SOCKS/Control ports (including 9900+).
pgrep -f "$TOR_COMMAND" 2>/dev/null | xargs kill -9 2>/dev/null
if [ -f "$TOR_PORTS_JSON" ] && command -v jq >/dev/null 2>&1; then
    for p in $(jq -r '.[] | .socks_port, .control_port' "$TOR_PORTS_JSON" 2>/dev/null); do
        lsof -ti :"$p" 2>/dev/null | xargs kill -9 2>/dev/null
    done
fi

rm -rf "$TOR_DATA_DIR" "$TOR_CONFIG_DIR"
mkdir -p "$TOR_DATA_DIR" "$TOR_CONFIG_DIR"
chmod 700 "$TOR_DATA_DIR" "$TOR_CONFIG_DIR"
success "Supervisor, Tor processes killed and directories reset"
