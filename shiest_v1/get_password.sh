#!/bin/bash

# Extracts TOR_PASSWORD from constants.py using cat and grep
# Usage: ./get_password.sh

source ./log.sh

# Extract TOR_PASSWORD, handling single or double quotes
TOR_PASSWORD=$(cat constants.py | grep '^TOR_PASSWORD =' | cut -d \" -f 2 2>/dev/null || cat constants.py | grep '^TOR_PASSWORD =' | cut -d "'" -f 2 2>/dev/null)

if [ -z "$TOR_PASSWORD" ]; then
    error "Failed to extract TOR_PASSWORD from constants.py 😈"
    exit 1
fi

# Output only the password
echo "$TOR_PASSWORD"