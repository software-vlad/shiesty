#!/bin/bash
# Generates torrc files for N instances or a single --port aligned to spacing 10.

[ -f "./log.sh" ] && source "./log.sh" || { echo "ERROR: log.sh missing!"; exit 1; }

INSTANCES=""
PORT=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --port) PORT="$2"; shift 2 ;;
        *) [ -z "$INSTANCES" ] && INSTANCES="$1" && shift || { error "Usage: $0 <instances> | --port <port>"; exit 1; } ;;
    esac
done

if [ -n "$PORT" ]; then
    [[ "$PORT" =~ ^[0-9]+$ ]] || { error "Port must be a number"; exit 1; }
    [ "$PORT" -lt 1024 ] || [ "$PORT" -gt 65535 ] && { error "Port out of range"; exit 1; }
    [ $(( (PORT - 9050) % 10 )) -ne 0 ] && { error "Port must align with spacing 10 (e.g., 9050, 9900)"; exit 1; }
    INSTANCES=1
    INSTANCE_NUM=$(( (PORT - 9050) / 10 ))
else
    [ -z "$INSTANCES" ] && { error "Usage: $0 <instances> | --port <port>"; exit 1; }
    [[ "$INSTANCES" =~ ^[0-9]+$ ]] || { error "Instances must be a number"; exit 1; }
    INSTANCE_NUM=0
fi

TOR_CONFIG_DIR="$(pwd)/tor_configs"
TOR_DATA_DIR="$(pwd)/tor_data"

# Read TOR_PASSWORD directly from constants.py to avoid an extra helper script.
TOR_PASSWORD=$(grep '^TOR_PASSWORD = ' constants.py 2>/dev/null | sed -E "s/TOR_PASSWORD = ['\"](.*)['\"]/\1/" | head -1)
[ -z "$TOR_PASSWORD" ] && TOR_PASSWORD="shiestygoon"

TOR_COMMAND=$(grep '^TOR_COMMAND = ' constants.py 2>/dev/null | sed -E "s/TOR_COMMAND = ['\"](.*)['\"]/\1/" | head -1)
if [ -z "$TOR_COMMAND" ] || [ ! -x "$TOR_COMMAND" ]; then
    for path in "/opt/homebrew/bin/tor" "/usr/local/bin/tor" "/usr/bin/tor" "$(command -v tor)"; do
        [ -f "$path" ] && [ -x "$path" ] && TOR_COMMAND="$path" && break
    done
fi
[ -z "$TOR_COMMAND" ] && { error "Tor not found!"; exit 1; }

TOR_PASSWORD_HASH=$("$TOR_COMMAND" --hash-password "$TOR_PASSWORD" 2>/dev/null | grep '^16:' | head -1)
[ -z "$TOR_PASSWORD_HASH" ] && { error "Password hash failed"; exit 1; }

mkdir -p "$TOR_CONFIG_DIR" "$TOR_DATA_DIR"
chmod 700 "$TOR_CONFIG_DIR" "$TOR_DATA_DIR"

for i in $(seq "$INSTANCE_NUM" $((INSTANCE_NUM + INSTANCES - 1))); do
    SOCKS=$([ -n "$PORT" ] && echo "$PORT" || echo $((9050 + i * 10)))
    CTRL=$([ -n "$PORT" ] && echo $((PORT + 1)) || echo $((9051 + i * 10)))
    DATA="$TOR_DATA_DIR/tor$i"
    mkdir -p "$DATA"
    chmod 700 "$DATA"

    ./torrc_template.sh \
        --socks-port "$SOCKS" \
        --control-port "$CTRL" \
        --data-dir "$DATA" \
        --password-hash "$TOR_PASSWORD_HASH" > "$TOR_CONFIG_DIR/torrc$i" || {
        error "Failed to generate torrc$i"
        exit 1
    }
    chmod 600 "$TOR_CONFIG_DIR/torrc$i"
done

success "Generated $INSTANCES torrc file(s) using $TOR_COMMAND"
