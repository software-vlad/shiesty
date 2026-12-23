
#!/bin/bash

# init_many_shiesty.sh — Launch multiple Tor instances OR run proxy ping test
# USAGE:
#   Deploy: ./init_many_shiesty.sh --instances 20 --base-port 9050 --spacing 10
#   Test:   ./init_many_shiesty.sh --ping

source ./log.sh

# Default values
INSTANCES=""
BASE_PORT=9050
SPACING=10
PING_MODE=false

# Json file and tunnel
JSON_FILE="./tor_data/tor_ports.json"
TUNNEL_URL="http://127.0.0.1:8888/tor/https://check.torproject.org"
IP_TEST_URL="http://127.0.0.1:8888/tor/https://icanhazip.com"

TOR_DATA_DIR="./tor_data"
TOR_CONFIG_DIR="./tor_configs"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --instances)
            INSTANCES="$2"
            shift 2
            ;;
        --base-port)
            BASE_PORT="$2"
            shift 2
            ;;
        --spacing)
            SPACING="$2"
            shift 2
            ;;
        --ping)
            PING_MODE=true
            shift
            ;;
        --help)
            info "Usage: ./init_many_shiesty.sh [COMMAND] [OPTIONS]"
            info ""
            info "COMMANDS:"
            info "  --ping                  Run proxy health & IP uniqueness test"
            info ""
            info "DEPLOYMENT OPTIONS:"
            info "  --instances N           Number of Tor instances (MANDATORY for deploy)"
            info "  --base-port P           Starting SOCKS port (default: 9050)"
            info "  --spacing S             Port spacing between instances (default: 20)"
            info ""
            info "EXAMPLES:"
            info "  ./init_many_shiesty.sh --instances 15 --base-port 9100 --spacing 5"
            info "  ./init_many_shiesty.sh --ping"
            exit 0
            ;;
        *)
            error "Unknown option: $1 "
            exit 1
            ;;
    esac
done

# ========================
# PING MODE: Test Proxies
# ========================
if [ "$PING_MODE" = true ]; then
    info "═══════════════════════════════════════════════════════════"
    info "SHIESTY PROXY KILLER TESTER v2.0"
    info "Testing Stream Isolation via Unique SOCKS5 Usernames"
    info "═══════════════════════════════════════════════════════════"

    info "Checking tunnel server..."
    TUNNEL_CHECK=$(curl -s --max-time 5 "$TUNNEL_URL" 2>&1)
    if echo "$TUNNEL_CHECK" | grep -qi "congratulations"; then
        success "Tunnel server UP at http://127.0.0.1:8888"
    else
        error "Tunnel server DOWN! Start with: python3.12 serve_shiestys_tunnel.py "
        exit 1
    fi

    if [ ! -f "$JSON_FILE" ]; then
        error "$JSON_FILE not found! Run './init_many_shiesty.sh --instances N' first."
        exit 1
    fi

    if ! command -v jq &> /dev/null; then
        error "jq is required but not installed! Install with: apt install jq "
        exit 1
    fi

    info "Loading shiesty registry from $JSON_FILE"
    PORTS=$(jq -r '.[].socks_port' "$JSON_FILE" 2>/dev/null)
    if [ -z "$PORTS" ]; then
        error "No ports found in $JSON_FILE "
        exit 1
    fi

    TOTAL=0
    SUCCESS_TUNNEL=0
    FAILED_TUNNEL=0
    UNIQUE_IPS=()

    info "Testing IP uniqueness with multiple requests per goon..."
    info "Each request should get a DIFFERENT IP due to stream isolation"
    echo ""

    for port in $PORTS; do
        TOTAL=$((TOTAL + 1))
        info "Testing Goon on SocksPort $port..."

        # Test tunnel connectivity
        info "  → Tunnel connectivity test"
        TUNNEL_RESULT=$(curl -s --max-time 15 "$TUNNEL_URL" 2>&1)
        if echo "$TUNNEL_RESULT" | grep -qi "congratulations"; then
            success "  Tunnel ALIVE"
            SUCCESS_TUNNEL=$((SUCCESS_TUNNEL + 1))
        else
            error "  Tunnel FAILED "
            FAILED_TUNNEL=$((FAILED_TUNNEL + 1))
            continue
        fi

        # Test IP uniqueness with 5 requests
        info "  → Testing IP uniqueness (5 requests)..."
        GOON_IPS=()
        for req in {1..5}; do
            IP=$(curl -s --max-time 10 "$IP_TEST_URL" 2>/dev/null | tr -d ' \n')
            if [ -n "$IP" ] && [[ $IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
                GOON_IPS+=("$IP")
                UNIQUE_IPS+=("$IP")
                info "    Request $req: $IP"
            else
                error "    Request $req: FAILED"
            fi
            sleep 0.2
        done

        # Calculate uniqueness for this goon
        UNIQUE_COUNT=$(printf "%s\n" "${GOON_IPS[@]}" | sort -u | wc -l)
        UNIQUENESS=$((UNIQUE_COUNT * 100 / 5))
        if [ "$UNIQUENESS" -ge 80 ]; then
            success "  IP Uniqueness: $UNIQUE_COUNT/5 ($UNIQUENESS%) - EXCELLENT!"
        elif [ "$UNIQUENESS" -ge 60 ]; then
            warning "  IP Uniqueness: $UNIQUE_COUNT/5 ($UNIQUENESS%) - GOOD"
        else
            error "  IP Uniqueness: $UNIQUE_COUNT/5 ($UNIQUENESS%) - POOR "
        fi
        echo ""
    done

    info "═══════════════════════════════════════════════════════════"
    info "TEST SUMMARY"
    info "═══════════════════════════════════════════════════════════"
    info "Total Goons: $TOTAL"
    info "Tunnel Success: $SUCCESS_TUNNEL ($((SUCCESS_TUNNEL*100/TOTAL))%)"
    info "Tunnel Failed: $FAILED_TUNNEL"

    UNIQUE_IP_COUNT=$(printf "%s\n" "${UNIQUE_IPS[@]}" | sort -u | wc -l)
    TOTAL_REQUESTS=$((TOTAL * 5))
    UNIQUENESS_RATE=$((UNIQUE_IP_COUNT * 100 / TOTAL_REQUESTS))
    info "Total Requests: $TOTAL_REQUESTS"
    info "Unique IPs: $UNIQUE_IP_COUNT ($UNIQUENESS_RATE%)"

    if [ "$UNIQUENESS_RATE" -ge 80 ]; then
        success "EXCELLENT! Stream isolation working perfectly!"
    elif [ "$UNIQUENESS_RATE" -ge 60 ]; then
        warning "GOOD but could be better. Consider more goons or check Tor circuits."
    else
        error "POOR uniqueness! Stream isolation may not be working correctly. "
        error "Try: ./kill_shiestys.sh && ./init_many_shiesty.sh --instances N"
    fi

    info "═══════════════════════════════════════════════════════════"
    success "Testing complete!"
    info "For continuous monitoring: python3.12 ip_tester.py"
    exit 0
fi

# ========================
# DEPLOY MODE: Launch Instances
# ========================

# Validate deployment args
if [ -z "$INSTANCES" ]; then
    error "--instances is MANDATORY for deployment"
    info "Usage: ./init_many_shiesty.sh --instances N [--base-port P] [--spacing S]"
    info "Or run './init_many_shiesty.sh --ping' to test proxies"
    exit 1
fi

if ! [[ "$INSTANCES" =~ ^[0-9]+$ ]]; then
    error "Instances must be a number "
    exit 1
fi

if ! [[ "$BASE_PORT" =~ ^[0-9]+$ ]]; then
    error "Base port must be a number "
    exit 1
fi

if ! [[ "$SPACING" =~ ^[0-9]+$ ]]; then
    error "Spacing must be a number "
    exit 1
fi

echo ""
info "SHIESTY GANG DEPLOYMENT"
info "Launching $INSTANCES Tor instances starting at port $BASE_PORT with spacing $SPACING..."
echo ""

# Launch all instances (in bulk mode, no registry writes)
info "Launching $INSTANCES Tor instances..."
LAUNCHED=0
FAILED=0
SUCCESSFUL_PORTS=()

for i in $(seq 0 $((INSTANCES - 1))); do
    PORT=$((BASE_PORT + i * SPACING))
    info "Launching instance $i on port $PORT..."
    
    if ./init_one_shiesty.sh --port "$PORT" --bulk 2>&1 | grep -q "SOLO GOON DEPLOYED SUCCESSFULLY"; then
        LAUNCHED=$((LAUNCHED + 1))
        SUCCESSFUL_PORTS+=("$PORT")
        success "Instance $i launched: port $PORT"
    else
        FAILED=$((FAILED + 1))
        error "Instance $i failed: port $PORT"
    fi
    
    sleep 5  # Reduced stagger
done

# ========================
# CENTRALIZED JSON REGISTRY WRITE
# ========================
if [ $LAUNCHED -gt 0 ]; then
    info "Writing $LAUNCHED instances to central registry: $JSON_FILE"

    # Start fresh
    echo "[]" > "$JSON_FILE.tmp"
    trap 'rm -f "$JSON_FILE.tmp"' EXIT

    for PORT in "${SUCCESSFUL_PORTS[@]}"; do
        INSTANCE_NUM=$(( (PORT - 9050) / 10 ))
        CTRL_PORT=$((PORT + 1))
        DATA_DIR="$TOR_DATA_DIR/tor$INSTANCE_NUM"
        torrc="$TOR_CONFIG_DIR/torrc$INSTANCE_NUM"

        # Skip if torrc missing (safety)
        [ ! -f "$torrc" ] && continue

        ENTRY=$(jq -n \
            --arg port "$PORT" \
            --arg ctrl "$CTRL_PORT" \
            --arg instance "$INSTANCE_NUM" \
            --arg data_dir "$DATA_DIR" \
            --arg torrc "$torrc" \
            '{socks_port: ($port|tonumber), control_port: ($ctrl|tonumber), instance: ($instance|tonumber), data_dir: $data_dir, torrc: $torrc, pid: null}')

        # Atomic append
        tmp=$(mktemp)
        jq --argjson entry "$ENTRY" '. += [$entry]' "$JSON_FILE.tmp" > "$tmp" && mv "$tmp" "$JSON_FILE.tmp"
    done

    mv "$JSON_FILE.tmp" "$JSON_FILE"
    success "Central registry updated: $JSON_FILE"
else
    warning "No instances launched successfully. Skipping JSON write."
fi

echo ""
echo "======================================"
if [ $FAILED -eq 0 ] && [ $LAUNCHED -gt 0 ]; then
    success "ALL $LAUNCHED INSTANCES LAUNCHED SUCCESSFULLY"
    info "Registry: $JSON_FILE"
    info "Base port: $BASE_PORT | Spacing: $SPACING"
    info "Port range: $BASE_PORT - $((BASE_PORT + (INSTANCES - 1) * SPACING))"
    echo ""
    info "Test with: ./init_many_shiesty.sh --ping"
else
    warning "PARTIAL SUCCESS: $LAUNCHED launched, $FAILED failed "
    [ $LAUNCHED -gt 0 ] && info "Registry written with $LAUNCHED entries"
    info "Check logs in ./tor_data/torN/tor.log"
fi
echo "======================================"