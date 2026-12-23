#!/bin/bash
# Shared color logging helpers for shell scripts.

GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

success() { echo -e "${GREEN}[OK] $1${NC}"; }
info()    { echo -e "${CYAN}[INFO] $1${NC}"; }
warning() { echo -e "${YELLOW}[WARN] $1${NC}"; }
error()   { echo -e "${RED}[ERR] $1${NC}"; }
