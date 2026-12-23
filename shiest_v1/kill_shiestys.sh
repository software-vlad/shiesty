#!/bin/bash

source ./log.sh

TOR_DATA_DIR="$(pwd)/tor_data"
TOR_CONFIG_DIR="$(pwd)/tor_configs"
TOR_PORTS_JSON="$TOR_DATA_DIR/tor_ports.json"
TOR_COMMAND="/opt/homebrew/bin/tor"
TEMP_FILES_PATTERN="tor*"
TUNNEL_PORT=8888

KILL_TUNNEL=1
while [[ $# -gt 0 ]]; do
    case $1 in
        --kill-tunnel=*)
            value="${1#*=}"
            case $value in
                True|true|1) KILL_TUNNEL=1 ;;
                False|false|0) KILL_TUNNEL=0 ;;
                *) error "Invalid --kill-tunnel: $value 😈"; exit 1 ;;
            esac
            shift
            ;;
        *) error "Unknown argument: $1 😤"; exit 1 ;;
    esac
done

kill_tunnel_server() {
    info "Killing tunnel server on port ${TUNNEL_PORT}... 🥷"
    TUNNEL_PIDS=$(lsof -ti :${TUNNEL_PORT} 2>/dev/null)
    if [ -n "$TUNNEL_PIDS" ]; then
        for pid in $TUNNEL_PIDS; do
            kill -9 "$pid" 2>/dev/null
            sleep 0.5
            if ! ps -p "$pid" >/dev/null 2>&1; then
                success "Tunnel PID $pid killed 💪"
            else
                warning "Tunnel PID $pid persists 😈"
            fi
        done
    else
        success "No tunnel server found 🥶"
    fi
    PYTHON_PIDS=$(pgrep -f "serve_shiestys_tunnel.py")
    if [ -n "$PYTHON_PIDS" ]; then
        for pid in $PYTHON_PIDS; do
            kill -9 "$pid" 2>/dev/null
            sleep 0.5
            if ! ps -p "$pid" >/dev/null 2>&1; then
                success "Python PID $pid killed 💸"
            else
                warning "Python PID $pid persists 😤"
            fi
        done
    fi
    if lsof -ti :${TUNNEL_PORT} >/dev/null 2>&1; then
        fuser -k -9 ${TUNNEL_PORT}/tcp >/dev/null 2>&1
        sleep 0.5
        if ! lsof -ti :${TUNNEL_PORT} >/dev/null 2>&1; then
            success "Port ${TUNNEL_PORT} cleared 💪"
        else
            error "Port ${TUNNEL_PORT} still blocked 😈"
        fi
    else
        success "Port ${TUNNEL_PORT} free 🥶"
    fi
}

cleanup_files() {
    info "Cleaning Tor files... 🐍"
    for dir in "$TOR_DATA_DIR" "$TOR_CONFIG_DIR"; do
        if [ -d "$dir" ]; then
            rm -rf "$dir" 2>/dev/null || sudo rm -rf "$dir"
            if [ ! -d "$dir" ]; then
                success "$dir destroyed 💸"
            else
                warning "Could not remove $dir 😤"
            fi
        else
            success "$dir does not exist 🥶"
        fi
    done
    if [ -f "$TOR_PORTS_JSON" ]; then
        rm -f "$TOR_PORTS_JSON" 2>/dev/null || sudo rm -f "$TOR_PORTS_JSON"
        if [ ! -f "$TOR_PORTS_JSON" ]; then
            success "tor_ports.json destroyed 💪"
        else
            warning "Could not remove tor_ports.json 😈"
        fi
    fi
    FOUND_COUNT=$(find /tmp -type f -name "$TEMP_FILES_PATTERN" 2>/dev/null | wc -l)
    if [ "$FOUND_COUNT" -gt 0 ]; then
        find /tmp -type f -name "$TEMP_FILES_PATTERN" -delete 2>/dev/null
        success "Cleaned $FOUND_COUNT stray files from /tmp 💸"
    else
        success "No stray files in /tmp 🥶"
    fi
}

info "SHIESTY KILLER - FULL DESTRUCTION 🥷"
[ $KILL_TUNNEL -eq 1 ] && kill_tunnel_server || warning "Skipping tunnel server kill 😈"

info "Killing Tor processes... 🐍"
TOR_PIDS=$(pgrep -f "$TOR_COMMAND")
if [ -n "$TOR_PIDS" ]; then
    for pid in $TOR_PIDS; do
        kill -9 "$pid" 2>/dev/null
        sleep 0.5
        if ! ps -p "$pid" >/dev/null 2>&1; then
            success "Tor PID $pid killed 💪"
        else
            warning "Tor PID $pid persists 😤"
        fi
    done
else
    success "No Tor processes found 🥶"
fi

info "Clearing ports 9050-9249... 🥷"
cleared=0
blocked=0
for port in {9050..9249}; do
    if lsof -ti :$port >/dev/null 2>&1; then
        fuser -k -9 $port/tcp >/dev/null 2>&1
        sleep 0.5
        if ! lsof -ti :$port >/dev/null 2>&1; then
            cleared=$((cleared + 1))
        else
            blocked=$((blocked + 1))
            warning "Port $port still in use 😈"
        fi
    fi
done
[ $cleared -gt 0 ] && success "Cleared $cleared ports 💸"
[ $blocked -gt 0 ] && error "$blocked ports still blocked 😤"

cleanup_files

info "Verifying ports... 🐍"
open_ports=$(lsof -i :9050-9249 | grep LISTEN | awk '{print $9}' | cut -d: -f2 | sort -u)
if [ -z "$open_ports" ]; then
    success "All ports cleared 💪"
else
    error "Ports still open: $open_ports 😈"
    for port in $open_ports; do
        fuser -k -9 $port/tcp >/dev/null 2>&1
    done
    sleep 0.5
    open_ports=$(lsof -i :9050-9249 | grep LISTEN | awk '{print $9}' | cut -d: -f2 | sort -u)
    if [ -z "$open_ports" ]; then
        success "All ports cleared after second attempt 💸"
    else
        error "Failed to clear ports: $open_ports 😤"
    fi
fi

mkdir -p "$TOR_DATA_DIR" "$TOR_CONFIG_DIR"
chmod -R u+rw "$TOR_DATA_DIR" "$TOR_CONFIG_DIR"
for i in {0..99}; do
    mkdir -p "$TOR_DATA_DIR/tor$i"
    chmod 700 "$TOR_DATA_DIR/tor$i"
done
success "Clean structure created for up to 100 goons 🥶"
success "DESTRUCTION COMPLETE 🥷"