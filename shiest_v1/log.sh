#!/bin/bash

# Logging functions for shell scripts, mirroring my_logging.py style. 🥷

# Colors
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
MAGENTA='\033[0;35m'
BLUE='\033[0;34m'
NC='\033[0m'

# Emoji Constants
SUCCESS_EMOJI="💪"
INFO_EMOJI="🥷"
WARNING_EMOJI="😈"
ERROR_EMOJI="😤"
DEBUG_EMOJI="🐍"

success() {
    echo -e "${GREEN}${SUCCESS_EMOJI} $1${NC}"
}

info() {
    echo -e "${CYAN}${INFO_EMOJI} $1${NC}"
}

warning() {
    echo -e "${YELLOW}${WARNING_EMOJI} $1${NC}"
}

error() {
    echo -e "${RED}${ERROR_EMOJI} $1${NC}"
}

debug() {
    if [ "$VERBOSE" = "True" ]; then
        echo -e "${BLUE}${DEBUG_EMOJI} $1${NC}"
    fi
}