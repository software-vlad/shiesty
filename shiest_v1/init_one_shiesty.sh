
#!/bin/bash

# init_one_shiesty.sh — Launch, ping, or kill a single Tor instance
# COMMAND LINE USAGE:
# ./init_one_shiesty.sh --port 9900
#   → Launch one Tor on SOCKS:9900, Control:9901
# ./init_one_shiesty.sh --port 9900 --ping
#   → Check if Tor on port 9900 is alive
# ./init_one_shiesty.sh --port 9900 --kill
#   → Kill + delete Tor instance on port 9900
# ./init_one_shiesty.sh --port 9900 --bulk
#   → Launch in bulk mode (skip registry update)
# --port is MANDATORY

source ./log.sh

# Paths (from Python constants.py)
TOR_DATA_DIR="$(pwd)/tor_data"
TOR_CONFIG_DIR="$(pwd)/tor_configs"
TOR_PORTS_JSON="$TOR_DATA_DIR/tor_ports.json"  # CENTRAL REGISTRY
TOR_COMMAND="/opt/homebrew/bin/tor"

# Default values
PORT=""
ACTION="start"
BULK_MODE=false

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --port)
            PORT="$2"
            shift 2
            ;;
        --ping)
            ACTION="ping"
            shift
            ;;
        --kill)
            ACTION="kill"
            shift
            ;;
        --bulk)
            BULK_MODE=true
            shift
            ;;
        --help)
            info "Usage: ./init_one_shiesty.sh --port PORT [OPTIONS]"
            info "Options:"
            info "  --port N     SOCKS port (MANDATORY, control port = N+1)"
            info "  --ping       Check if instance is alive"
            info "  --kill       Kill instance and cleanup"
            info "  --bulk       Skip registry update (used by init_many_shiesty.sh)"
            exit 0
            ;;
        *)
            error "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Validate port
if [ -z "$PORT" ]; then
    error "--port is MANDATORY"
    info "Usage: ./init_one_shiesty.sh --port PORT [--ping|--kill|--bulk]"
    exit 1
fi

if ! [[ "$PORT" =~ ^[0-9]+$ ]]; then
    error "Port must be a number"
    exit 1
fi

if [ "$PORT" -lt 1024 ] || [ "$PORT" -gt 65535 ]; then
    error "Port out of range (1024-65535)"
    exit 1
fi

# Calculate instance number and control port
INSTANCE_NUM=$(( (PORT - 9050) / 10 ))
CTRL_PORT=$((PORT + 1))

# Verify TOR_COMMAND exists
if [ ! -x "$TOR_COMMAND" ]; then
    warning "TOR_COMMAND ($TOR_COMMAND) not executable, searching..."
    TOR_COMMAND=$(which tor)
    if [ -z "$TOR_COMMAND" ] || [ ! -x "$TOR_COMMAND" ]; then
        error "No valid Tor binary found. Install with 'brew install tor'"
        exit 1
    fi
    success "Using Tor binary: $TOR_COMMAND"
fi

# Function to check if port is listening (RELIABLE)
check_port() {
    local port=$1
    if lsof -nP -iTCP:$port -sTCP:LISTEN >/dev/null 2>&1; then
        return 0
    fi
    if netstat -an 2>/dev/null | grep "LISTEN" | grep -q "[.:]$port "; then
        return 0
    fi
    return 1
}

# Function to get PID for a torrc file
get_tor_pid() {
    local torrc=$1
    pgrep -f "$TOR_COMMAND.*$torrc" 2>/dev/null | head -1
}

# ===================================
# ACTION: START
# ===================================
if [ "$ACTION" = "start" ]; then
    info "SOLO SHIESTY LAUNCHER"
    info "Launching Tor instance on SOCKS:$PORT CTRL:$CTRL_PORT..."

    # Check if port is already in use
    if check_port "$PORT"; then
        error "Port $PORT already in use"
        info "Use --kill first to clean up, or choose different port"
        exit 1
    fi

    # Generate torrc
    info "Generating torrc configuration..."
    ./generate_torrcs.sh --port "$PORT" || {
        error "Failed to generate torrc for port $PORT"
        exit 1
    }

    torrc="$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"

    if [ ! -f "$torrc" ]; then
    error "torrc$INSTANCE_NUM not found after generation"
        exit 1
    fi

    success "Configuration ready: $torrc"

    # Ensure data directory
    DATA_DIR="$TOR_DATA_DIR/tor$INSTANCE_NUM"
    mkdir -p "$DATA_DIR"
    chmod 700 "$DATA_DIR"

    # Launch Tor
    info "Starting Tor process..."
    nohup "$TOR_COMMAND" -f "$torrc" > "$DATA_DIR/tor.log" 2>&1 &
    pid=$!

    sleep 3

    if ! ps -p $pid >/dev/null 2>&1; then
        error "Tor process died immediately (PID $pid)"
        error "Check logs: cat $DATA_DIR/tor.log"
        if [ -f "$DATA_DIR/tor.log" ]; then
            warning "Last 10 lines of log:"
            tail -10 "$DATA_DIR/tor.log"
        fi
        exit 1
    fi

    success "Process started: PID=$pid"

    # Wait for port
    info "Waiting for Tor to establish circuit..."
    WAITED=0
    MAX_WAIT=30

    while [ $WAITED -lt $MAX_WAIT ]; do
        if check_port "$PORT"; then
            success "Port $PORT is listening"
            break
        fi

        if ! ps -p $pid >/dev/null 2>&1; then
            error "Tor process died during bootstrap"
            error "Check logs: cat $DATA_DIR/tor.log"
            exit 1
        fi

        sleep 2
        WAITED=$((WAITED + 2))
        [ $((WAITED % 10)) -eq 0 ] && info "Still bootstrapping... ($WAITED/${MAX_WAIT}s)"
    done

    if ! check_port "$PORT"; then
        error "Port $PORT not listening after ${MAX_WAIT}s"
        warning "Process still running (PID $pid), may need more time"
        info "Check logs: tail -f $DATA_DIR/tor.log"
        exit 1
    fi

    echo ""
    success "SOLO GOON DEPLOYED SUCCESSFULLY"
    info "SOCKS: $PORT | Control: $CTRL_PORT | PID: $pid"
    info "Instance: torrc$INSTANCE_NUM | Data: tor$INSTANCE_NUM"
    info "Logs: $DATA_DIR/tor.log"
    info "Test with: curl --socks5 127.0.0.1:$PORT https://check.torproject.org"

    # ===================================
    # AUTO-REGISTER IN tor_ports.json (SKIP IN BULK MODE)
    # ===================================
    if [ "$BULK_MODE" = "true" ]; then
        info "Bulk mode: skipping registry update (will be done centrally)"
    else
        info "Registering goon in central registry... $TOR_PORTS_JSON"

        if [ ! -f "$TOR_PORTS_JSON" ]; then
            echo "[]" > "$TOR_PORTS_JSON"
            success "Created new registry: $TOR_PORTS_JSON"
        fi

        if ! command -v jq &> /dev/null; then
            warning "jq not found — skipping registry update (install: brew install jq)"
        else
            NEW_ENTRY=$(jq -n \
                --arg port "$PORT" \
                --arg ctrl "$CTRL_PORT" \
                --arg instance "$INSTANCE_NUM" \
                --arg data_dir "$DATA_DIR" \
                --arg torrc "$torrc" \
                '{socks_port: ($port|tonumber), control_port: ($ctrl|tonumber), instance: ($instance|tonumber), data_dir: $data_dir, torrc: $torrc, pid: null}')

            EXISTS=$(jq --arg port "$PORT" 'any(.[]; .socks_port == ($port|tonumber))' "$TOR_PORTS_JSON" 2>/dev/null || echo "false")
            if [ "$EXISTS" = "true" ]; then
                warning "Port $PORT already registered. Updating entry..."
                tmp=$(mktemp)
                jq --arg port "$PORT" 'map(select(.socks_port != ($port|tonumber)))' "$TOR_PORTS_JSON" > "$tmp" && mv "$tmp" "$TOR_PORTS_JSON"
            fi

            tmp=$(mktemp)
            jq --argjson new "$NEW_ENTRY" '. += [$new]' "$TOR_PORTS_JSON" > "$tmp" && mv "$tmp" "$TOR_PORTS_JSON"
            [ $? -eq 0 ] && success "Goon registered in $TOR_PORTS_JSON" || error "Failed to update registry"
        fi
    fi

# ===================================
# ACTION: PING
# ===================================
elif [ "$ACTION" = "ping" ]; then
    torrc="$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"
    pid=$(get_tor_pid "$torrc")

    if check_port "$PORT"; then
        success "Port $PORT: ALIVE"
        if [ -n "$pid" ]; then
            success "Process: PID=$pid"
        else
            warning "Port active but no matching Tor process found"
        fi
        exit 0
    else
        error "Port $PORT: DEAD"
        if [ -n "$pid" ]; then
            warning "Process exists (PID=$pid) but port not listening"
            info "May be bootstrapping or misconfigured"
        else
            info "No Tor process found for this port"
        fi
        exit 1
    fi

# ===================================
# ACTION: KILL
# ===================================
elif [ "$ACTION" = "kill" ]; then
    info "SOLO SHIESTY EXTERMINATION"

    torrc="$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"
    DATA_DIR="$TOR_DATA_DIR/tor$INSTANCE_NUM"

    # Kill process
    pid=$(get_tor_pid "$torrc")
    if [ -n "$pid" ]; then
        info "Found Tor process: PID=$pid"
        kill -9 "$pid" 2>/dev/null
        sleep 1
        if ! ps -p "$pid" >/dev/null 2>&1; then
            success "Process killed: PID=$pid"
        else
            warning "Process persists after kill signal"
        fi
    else
        success "No Tor process found"
    fi

    # Clear port
    if check_port "$PORT"; then
        info "Clearing port $PORT..."
        lsof -ti :$PORT | xargs kill -9 2>/dev/null
        sleep 1
        if ! check_port "$PORT"; then
            success "Port cleared"
        else
            warning "Port still in use"
        fi
    fi

    # Delete files
    info "Destroying instance files..."

    if [ -f "$torrc" ]; then
        rm -f "$torrc"
        [ ! -f "$torrc" ] && success "Config destroyed: $torrc"
    fi

    if [ -d "$DATA_DIR" ]; then
        rm -rf "$DATA_DIR"
        [ ! -d "$DATA_DIR" ] && success "Data destroyed: $DATA_DIR"
    fi

    # REMOVE FROM REGISTRY
    if [ -f "$TOR_PORTS_JSON" ] && command -v jq &> /dev/null; then
        tmp=$(mktemp)
        jq --arg port "$PORT" 'map(select(.socks_port != ($port|tonumber)))' "$TOR_PORTS_JSON" > "$tmp" && mv "$tmp" "$TOR_PORTS_JSON"
        [ $? -eq 0 ] && success "Removed from registry: $TOR_PORTS_JSON"
    fi

    echo ""
    success "SOLO GOON EXTERMINATED"
    info "Port $PORT is free for reuse"
fi

