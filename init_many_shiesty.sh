#!/bin/bash
# Deploys N Tor instances in parallel-safe sequence or tests exit-IP uniqueness via --ping.

source ./log.sh

INSTANCES=""
BASE_PORT=9050
SPACING=10
PING_MODE=false

JSON_FILE="./tor_data/tor_ports.json"
TUNNEL_URL="http://127.0.0.1:8888/tor/https://check.torproject.org"
IP_TEST_URL="http://127.0.0.1:8888/tor/https://icanhazip.com"
TOR_DATA_DIR="./tor_data"
TOR_CONFIG_DIR="./tor_configs"

while [[ $# -gt 0 ]]; do
    case $1 in
        --instances) INSTANCES="$2"; shift 2 ;;
        --base-port) BASE_PORT="$2"; shift 2 ;;
        --spacing) SPACING="$2"; shift 2 ;;
        --ping) PING_MODE=true; shift ;;
        --help)
            info "Usage: ./init_many_shiesty.sh --instances N [--base-port P] [--spacing S] | --ping"
            exit 0
            ;;
        *) error "Unknown option: $1"; exit 1 ;;
    esac
done

if [ "$PING_MODE" = true ]; then
    TUNNEL_CHECK=$(curl -s --max-time 10 "$TUNNEL_URL" 2>&1)
    echo "$TUNNEL_CHECK" | grep -qi "congratulations" || {
        error "Tunnel server DOWN! Start with: python3 serve_shiesty_tunnel.py"
        exit 1
    }
    success "Tunnel server UP at http://127.0.0.1:8888"

    [ -f "$JSON_FILE" ] || { error "$JSON_FILE not found"; exit 1; }
    command -v jq >/dev/null 2>&1 || { error "jq is required"; exit 1; }

    PORTS=$(jq -r '.[].socks_port' "$JSON_FILE" 2>/dev/null)
    UNIQUE_IPS=()
    TOTAL=0

    for port in $PORTS; do
        TOTAL=$((TOTAL + 1))
        info "Testing instance on port $port (5 requests)..."
        for req in {1..5}; do
            IP=$(curl -s --max-time 15 "$IP_TEST_URL" 2>/dev/null | tr -d ' \n')
            if [[ $IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
                UNIQUE_IPS+=("$IP")
                info "  Req $req: $IP"
            else
                error "  Req $req: FAILED"
            fi
        done
    done

    UNIQUE_IP_COUNT=$(printf "%s\n" "${UNIQUE_IPS[@]}" | sort -u | wc -l | tr -d ' ')
    TOTAL_REQUESTS=$((TOTAL * 5))
    UNIQUENESS_RATE=$((UNIQUE_IP_COUNT * 100 / TOTAL_REQUESTS))
    success "Unique IPs: $UNIQUE_IP_COUNT / $TOTAL_REQUESTS ($UNIQUENESS_RATE%)"
    exit 0
fi

[ -z "$INSTANCES" ] && { error "--instances is MANDATORY"; exit 1; }
[[ "$INSTANCES" =~ ^[0-9]+$ ]] || { error "Instances must be a number"; exit 1; }
[[ "$BASE_PORT" =~ ^[0-9]+$ ]] || { error "Base port must be a number"; exit 1; }
[[ "$SPACING" =~ ^[0-9]+$ ]] || { error "Spacing must be a number"; exit 1; }

LAUNCHED=0
FAILED=0
SUCCESSFUL_PORTS=()

for i in $(seq 0 $((INSTANCES - 1))); do
    PORT=$((BASE_PORT + i * SPACING))
    if ./init_one_shiesty.sh --port "$PORT" --bulk 2>&1 | grep -q "SOLO GOON DEPLOYED SUCCESSFULLY"; then
        LAUNCHED=$((LAUNCHED + 1))
        SUCCESSFUL_PORTS+=("$PORT")
        success "Instance $i launched on port $PORT"
    else
        FAILED=$((FAILED + 1))
        error "Instance $i failed on port $PORT"
    fi
    sleep 1
done

if [ "$LAUNCHED" -gt 0 ]; then
    echo "[]" > "$JSON_FILE.tmp"
    trap 'rm -f "$JSON_FILE.tmp"' EXIT
    for PORT in "${SUCCESSFUL_PORTS[@]}"; do
        INSTANCE_NUM=$(( (PORT - 9050) / 10 ))
        CTRL_PORT=$((PORT + 1))
        ENTRY=$(jq -n --arg port "$PORT" --arg ctrl "$CTRL_PORT" --arg instance "$INSTANCE_NUM" \
            --arg data_dir "$TOR_DATA_DIR/tor$INSTANCE_NUM" --arg torrc "$TOR_CONFIG_DIR/torrc$INSTANCE_NUM" \
            '{socks_port: ($port|tonumber), control_port: ($ctrl|tonumber), instance: ($instance|tonumber), data_dir: $data_dir, torrc: $torrc, pid: null}')
        tmp=$(mktemp)
        jq --argjson entry "$ENTRY" '. += [$entry]' "$JSON_FILE.tmp" > "$tmp" && mv "$tmp" "$JSON_FILE.tmp"
    done
    mv "$JSON_FILE.tmp" "$JSON_FILE"
    success "Deployed $LAUNCHED/$INSTANCES instances -> $JSON_FILE"
fi
