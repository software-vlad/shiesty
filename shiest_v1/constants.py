
# constants.py
# ------------------------------------------------------------
#  Shiesty Proxy Killer – ONE SOURCE OF TRUTH
#  Import with:   from constants import *
# ------------------------------------------------------------

from __future__ import annotations
import os
from pathlib import Path

# ------------------------------------------------------------------
#  Paths
# ------------------------------------------------------------------
TOR_DATA_DIR = "./tor_data"
TOR_CONFIG_DIR = "./tor_configs"
TOR_PORTS_JSON = f"{TOR_DATA_DIR}/tor_ports.json"          # <-- critical file

# ------------------------------------------------------------------
#  Tor runtime
# ------------------------------------------------------------------
TOR_COMMAND = "/opt/homebrew/bin/tor"                     # verify on your system
TOR_PASSWORD = "your_secure_password_here"                # <-- CHANGE THIS!
START_SOCKS_PORT = 9050
START_CONTROL_PORT = 9051
PORT_SPACING_DEFAULT = 10
INSTANCES_DEFAULT = 20                                    # 20 goons → great diversity
MAX_INSTANCES = 200
SLEEP_AFTER_EACH_BIRTH = 30                               # stable bootstrap
BOOTSTRAP_TIMEOUT = 180                                   # robust startup

# ------------------------------------------------------------------
#  Server / request handling
# ------------------------------------------------------------------
SERVER_HOST = "127.0.0.1"
SERVER_PORT = 8888
REQUEST_TIMEOUT = 120                                      # LLM calls can be long
SOCKS_TIMEOUT = 10
MAX_CONCURRENT_REQUESTS = 200
MAX_SPAWN_RETRIES = 10
BASE_BATCH_DELAY = 1.0
MAX_BACKOFF = 10.0
INITIAL_RETRY_DELAY = 0.01

# ------------------------------------------------------------------
#  Client (hammer) settings
# ------------------------------------------------------------------
MAX_CONCURRENT = 100            # how many parallel requests the hammer may fire
REQUESTS_PER_BATCH = 500       # how many IPs per batch (tune to your RAM)

# ------------------------------------------------------------------
#  Smart-server circuit logic
# ------------------------------------------------------------------
MIN_TIME_BETWEEN_ROTATIONS = 10.0   # prevent NEWNYM spam
CIRCUIT_STABILIZATION_DELAY = 2.0   # let new circuit settle
RATE_LIMIT_BACKOFF = 30.0           # long pause on 403

# ------------------------------------------------------------------
#  Logging / thresholds
# ------------------------------------------------------------------
VERBOSE = True
SUCCESS_THRESHOLD = 0.7