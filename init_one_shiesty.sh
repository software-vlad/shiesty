#!/bin/bash
# Starts, checks, or kills a single Tor instance by SOCKS port.

source ./log.sh

TOR_DATA_DIR="$(pwd)/tor_data"
TOR_CONFIG_DIR="$(pwd)/tor_configs"
TOR_PORTS_JSON="$TOR_DATA_DIR/tor_ports.json"
TOR_COMMAND=$(grep '^TOR_COMMAND = ' constants.py 2>/dev/null | sed -E "s/TOR_COMMAND = ['\"](.*)['\"]/\1/" | head -1)
[ -z "$TOR_COMMAND" ] && TOR_COMMAND="/opt/homebrew/bin/tor"

PORT=""
ACTION="start"
BULK_MODE=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --port) PORT="$2"; shift 2 ;;
        --ping) ACTION="ping"; shift ;;
        --kill) ACTION="kill"; shift ;;
        --bulk) BULK_MODE=true; shift ;;
        --help)
            info "Usage: ./init_one_shiesty.sh --port PORT [--ping|--kill|--bulk]"
            exit 0
            ;;
        *) error "Unknown option: $1"; exit 1 ;;
    esac
done

[ -z "$PORT" ] && { error "--port is MANDATORY"; exit 1; }
[[ "$PORT" =~ ^[0-9]+$ ]] || { error "Port must be a number"; exit 1; }
[ "$PORT" -lt 1024 ] || [ "$PORT" -gt 65535 ] && { error "Port out of range (1024-65535)"; exit 1; }

INSTANCE_NUM=$(( (PORT - 9050) / 10 ))
CTRL_PORT=$((PORT + 1))

if [ ! -x "$TOR_COMMAND" ]; then
    TOR_COMMAND=$(command -v tor)
    [ -z "$TOR_COMMAND" ] && { error "Tor binary not found"; exit 1; }
fi

check_port() {
    lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1
}

get_tor_pid() {
    pgrep -f "$TOR_COMMAND.*$1" 2>/dev/null | head -1
}

if [ "$ACTION" = "start" ]; then
    check_port "$PORT" && { error "Port $PORT already in use"; exit 1; }

    ./generate_torrcs.sh --port "$PORT" || exit 1
    torrc="$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"
    DATA_DIR="$TOR_DATA_DIR/tor$INSTANCE_NUM"
    mkdir -p "$DATA_DIR" && chmod 700 "$DATA_DIR"

    nohup "$TOR_COMMAND" -f "$torrc" > "$DATA_DIR/tor.log" 2>&1 &
    pid=$!
    sleep 2

    ps -p "$pid" >/dev/null 2>&1 || { error "Tor died (PID $pid); see $DATA_DIR/tor.log"; exit 1; }

    WAITED=0
    while [ $WAITED -lt 30 ]; do
        check_port "$PORT" && break
        ps -p "$pid" >/dev/null 2>&1 || { error "Tor died during bootstrap"; exit 1; }
        sleep 1
        WAITED=$((WAITED + 1))
    done

    check_port "$PORT" || { error "Port $PORT not listening after 30s"; exit 1; }
    success "SOLO GOON DEPLOYED SUCCESSFULLY (SOCKS:$PORT CTRL:$CTRL_PORT PID:$pid)"

    if [ "$BULK_MODE" = "false" ] && command -v jq >/dev/null 2>&1; then
        [ ! -f "$TOR_PORTS_JSON" ] && echo "[]" > "$TOR_PORTS_JSON"
        NEW_ENTRY=$(jq -n --arg port "$PORT" --arg ctrl "$CTRL_PORT" --arg instance "$INSTANCE_NUM" --arg data_dir "$DATA_DIR" --arg torrc "$torrc" \
            '{socks_port: ($port|tonumber), control_port: ($ctrl|tonumber), instance: ($instance|tonumber), data_dir: $data_dir, torrc: $torrc, pid: null}')
        tmp=$(mktemp)
        jq --arg port "$PORT" --argjson new "$NEW_ENTRY" 'map(select(.socks_port != ($port|tonumber))) + [$new]' "$TOR_PORTS_JSON" > "$tmp" && mv "$tmp" "$TOR_PORTS_JSON"
    fi

elif [ "$ACTION" = "ping" ]; then
    check_port "$PORT" && { success "Port $PORT: ALIVE"; exit 0; } || { error "Port $PORT: DEAD"; exit 1; }

elif [ "$ACTION" = "kill" ]; then
    torrc="$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"
    DATA_DIR="$TOR_DATA_DIR/tor$INSTANCE_NUM"
    pid=$(get_tor_pid "$torrc")
    [ -n "$pid" ] && kill -9 "$pid" 2>/dev/null
    lsof -ti :"$PORT" 2>/dev/null | xargs kill -9 2>/dev/null
    rm -f "$torrc"
    rm -rf "$DATA_DIR"
    if [ -f "$TOR_PORTS_JSON" ] && command -v jq >/dev/null 2>&1; then
        tmp=$(mktemp)
        jq --arg port "$PORT" 'map(select(.socks_port != ($port|tonumber)))' "$TOR_PORTS_JSON" > "$tmp" && mv "$tmp" "$TOR_PORTS_JSON"
    fi
    success "SOLO GOON EXTERMINATED (port $PORT)"
fi
