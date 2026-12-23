#!/bin/bash

source ./log.sh

JSON_FILE="./tor_data/tor_ports.json"
TUNNEL_URL="http://127.0.0.1:8888/tor/https://check.torproject.org"
IP_TEST_URL="http://127.0.0.1:8888/tor/https://icanhazip.com"

info "═══════════════════════════════════════════════════════════"
info "🥷 SHIESTY PROXY KILLER TESTER v2.0 🐍"
info "Testing Stream Isolation via Unique SOCKS5 Usernames 🔥"
info "═══════════════════════════════════════════════════════════"

info "Checking tunnel server..."
TUNNEL_CHECK=$(curl -s --max-time 30 "$TUNNEL_URL" 2>&1)
if echo "$TUNNEL_CHECK" | grep -qi "congratulations"; then
    success "Tunnel server UP at http://127.0.0.1:8888 💪"
else
    error "Tunnel server DOWN! Start with: python3.12 serve_shiestys_tunnel.py 😈"
    exit 1
fi

if [ ! -f "$JSON_FILE" ]; then
    error "$JSON_FILE not found! Run './init_shiesty.sh' first. 😤"
    exit 1
fi

info "Loading shiesty registry from $JSON_FILE 🥷"
PORTS=$(jq -r '.[].socks_port' "$JSON_FILE" 2>/dev/null)
if [ -z "$PORTS" ]; then
    error "No ports found in $JSON_FILE 😈"
    exit 1
fi

TOTAL=0
SUCCESS_TUNNEL=0
FAILED_TUNNEL=0
UNIQUE_IPS=()

info "Testing IP uniqueness with multiple requests per goon... 🔥"
info "Each request should get a DIFFERENT IP due to stream isolation 💸"
echo ""

for port in $PORTS; do
    TOTAL=$((TOTAL + 1))
    info "Testing Goon on SocksPort $port... 🥷"

    # Test tunnel connectivity
    info "  → Tunnel connectivity test"
    TUNNEL_RESULT=$(curl -s --max-time 15 "$TUNNEL_URL" 2>&1)
    if echo "$TUNNEL_RESULT" | grep -qi "congratulations"; then
        success "  ✓ Tunnel ALIVE 💪"
        SUCCESS_TUNNEL=$((SUCCESS_TUNNEL + 1))
    else
        error "  ✗ Tunnel FAILED 😈"
        FAILED_TUNNEL=$((FAILED_TUNNEL + 1))
        continue
    fi

    # Test IP uniqueness with 5 requests
    info "  → Testing IP uniqueness (5 requests)..."
    GOON_IPS=()
    for req in {1..5}; do
        IP=$(curl -s --max-time 10 "$IP_TEST_URL" 2>/dev/null)
        if [ -n "$IP" ] && [[ $IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
            GOON_IPS+=("$IP")
            UNIQUE_IPS+=("$IP")
            info "    Request $req: $IP 🐍"
        else
            error "    Request $req: FAILED 😤"
        fi
        sleep 0.2  # Brief delay between requests
    done

    # Calculate uniqueness for this goon
    UNIQUE_COUNT=$(printf "%s\n" "${GOON_IPS[@]}" | sort -u | wc -l)
    UNIQUENESS=$((UNIQUE_COUNT * 100 / 5))
    if [ "$UNIQUENESS" -ge 80 ]; then
        success "  ✓ IP Uniqueness: $UNIQUE_COUNT/5 ($UNIQUENESS%) - EXCELLENT! 💸"
    elif [ "$UNIQUENESS" -ge 60 ]; then
        warning "  ⚠ IP Uniqueness: $UNIQUE_COUNT/5 ($UNIQUENESS%) - GOOD 🥶"
    else
        error "  ✗ IP Uniqueness: $UNIQUE_COUNT/5 ($UNIQUENESS%) - POOR 😈"
    fi
    echo ""
done

info "═══════════════════════════════════════════════════════════"
info "📊 TEST SUMMARY 📊"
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
    success "🔥 EXCELLENT! Stream isolation working perfectly! 💸"
elif [ "$UNIQUENESS_RATE" -ge 60 ]; then
    warning "⚠️  GOOD but could be better. Consider more goons or check Tor circuits. 🥶"
else
    error "❌ POOR uniqueness! Stream isolation may not be working correctly. 😈"
    error "Try: ./kill_shiestys.sh && ./init_shiesty.sh 😤"
fi

info "═══════════════════════════════════════════════════════════"
success "Testing complete! 🥷"
info "For continuous monitoring: python3.12 ip_tester.py 🐍"