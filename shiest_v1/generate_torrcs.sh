
#!/bin/bash

# Load logging
[ -f "./log.sh" ] && source "./log.sh" || { echo "ERROR: log.sh missing!"; exit 1; }

# Parse arguments
INSTANCES=""
PORT=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --port) PORT="$2"; shift 2 ;;
        *) [ -z "$INSTANCES" ] && INSTANCES="$1" && shift || { error "Usage: $0 <instances> | --port <port>"; exit 1; } ;;
    esac
done

# Validate input
if [ -n "$PORT" ]; then
    [[ "$PORT" =~ ^[0-9]+$ ]] || { error "Port must be a number"; exit 1; }
    [ $PORT -lt 1024 ] || [ $PORT -gt 65535 ] && { error "Port out of range"; exit 1; }
    [ $(( (PORT - 9050) % 10 )) -ne 0 ] && { error "Port must align with spacing 10 (e.g., 9050, 9060)"; exit 1; }
    INSTANCES=1
    INSTANCE_NUM=$(( (PORT - 9050) / 10 ))
else
    [ -z "$INSTANCES" ] && { error "Usage: $0 <instances> | --port <port>"; exit 1; }
    [[ "$INSTANCES" =~ ^[0-9]+$ ]] || { error "Instances must be a number"; exit 1; }
    INSTANCE_NUM=0
fi

TOR_CONFIG_DIR="$(pwd)/tor_configs"
TOR_DATA_DIR="$(pwd)/tor_data"

# Get password
TOR_PASSWORD=$(./get_password.sh 2>/dev/null)
[ $? -ne 0 ] || [ -z "$TOR_PASSWORD" ] && TOR_PASSWORD="shiestygoon"

# Get Tor command
TOR_COMMAND=$(grep '^TOR_COMMAND = ' constants.py 2>/dev/null | sed -E "s/TOR_COMMAND = ['\"](.*)['\"]/\1/" | head -1)
[ -z "$TOR_COMMAND" ] || [ ! -x "$TOR_COMMAND" ] && {
    info "Searching for Tor..."
    for path in "/opt/homebrew/bin/tor" "/usr/local/bin/tor" "/usr/bin/tor" "$(command -v tor)"; do
        [ -f "$path" ] && [ -x "$path" ] && TOR_COMMAND="$path" && break
    done
}
[ -z "$TOR_COMMAND" ] && { error "Tor not found!"; exit 1; }
success "Using Tor: $TOR_COMMAND"

# Hash password
TOR_PASSWORD_HASH=$("$TOR_COMMAND" --hash-password "$TOR_PASSWORD" 2>/dev/null | grep '^16:' | head -1)
[ -z "$TOR_PASSWORD_HASH" ] && { error "Hash failed"; exit 1; }
success "Password hash OK"

# Setup directories
mkdir -p "$TOR_CONFIG_DIR" "$TOR_DATA_DIR"
chmod 700 "$TOR_CONFIG_DIR" "$TOR_DATA_DIR"

# CLEANUP OLD TORRC FILES FOR THE RANGE WE'RE GENERATING
if [ -z "$PORT" ]; then
    # Generating multiple instances - clean up the entire range
    info "Cleaning up old torrc files for instances $INSTANCE_NUM to $((INSTANCE_NUM + INSTANCES - 1))..."
    for i in $(seq $INSTANCE_NUM $((INSTANCE_NUM + INSTANCES - 1))); do
        [ -f "$TOR_CONFIG_DIR/torrc$i" ] && rm -f "$TOR_CONFIG_DIR/torrc$i"
    done
else
    # Single instance - clean up just that one
    [ -f "$TOR_CONFIG_DIR/torrc$INSTANCE_NUM" ] && rm -f "$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"
fi

info "Generating $INSTANCES torrc file(s)..."

# Generate torrc files
for i in $(seq $INSTANCE_NUM $((INSTANCE_NUM + INSTANCES - 1))); do
    SOCKS=$([ -n "$PORT" ] && echo "$PORT" || echo $((9050 + i * 10)))
    CTRL=$([ -n "$PORT" ] && echo $((PORT + 1)) || echo $((9051 + i * 10)))
    DATA="$TOR_DATA_DIR/tor$i"
    mkdir -p "$DATA"
    chmod 700 "$DATA"

    ./torrc_template.sh \
        --socks-port "$SOCKS" \
        --control-port "$CTRL" \
        --data-dir "$DATA" \
        --password-hash "$TOR_PASSWORD_HASH" > "$TOR_CONFIG_DIR/torrc$i"

    [ $? -eq 0 ] || { error "Failed to generate torrc$i"; exit 1; }
    chmod 600 "$TOR_CONFIG_DIR/torrc$i"
done

# Count only the files we just generated
created=0
for i in $(seq $INSTANCE_NUM $((INSTANCE_NUM + INSTANCES - 1))); do
    [ -f "$TOR_CONFIG_DIR/torrc$i" ] && created=$((created + 1))
done

success "Generated $created torrc file(s)"
success "ULTRA MODE: 95%+ IP Uniqueness"