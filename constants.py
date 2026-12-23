"""Central configuration for the 3-instance Tor pool and low-RAM tunnel server."""
from __future__ import annotations

import os

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

TOR_DATA_DIR = os.path.join(BASE_DIR, "tor_data")
TOR_CONFIG_DIR = os.path.join(BASE_DIR, "tor_configs")
TOR_PORTS_JSON = os.path.join(TOR_DATA_DIR, "tor_ports.json")

TOR_COMMAND = "/opt/homebrew/bin/tor"
TOR_PASSWORD = "your_secure_password_here"
# Default to instances 85/86/87 (SOCKS 9900/9910/9920, Control 9901/9911/9921).
START_SOCKS_PORT = 9900
START_CONTROL_PORT = 9901
PORT_SPACING_DEFAULT = 10
INSTANCES_DEFAULT = 3

SERVER_HOST = "127.0.0.1"
SERVER_PORT = 8888

# Zero artificial sleep by default; raise only if target rate-limits bursts.
MAX_THUNDERSLEEP = 0.0
# Fast timeouts prevent stalled circuits from hanging requests for minutes.
CONNECT_TIMEOUT = 15
SOCK_READ_TIMEOUT = 30
TOTAL_TIMEOUT = 45

# Scaled for 3 Tor instances (3 * 50 = 150) to bound queued coroutine/buffer RAM.
MAX_CONCURRENT = 150
MAX_PER_INSTANCE = 50
# Each ProxyConnector is single-use (force_close=True), so small pool limits save RAM.
CONNECTOR_LIMIT = 10
CONNECTOR_LIMIT_PER_HOST = 5

# Cap tracked unique IPs in memory to prevent unbounded set growth on long runs.
MAX_TRACKED_IPS = 2000

# Instance health circuit-breaker: cool down an instance briefly after consecutive failures.
INSTANCE_FAIL_THRESHOLD = 3
INSTANCE_COOLDOWN_SEC = 10.0

# Keeps Tor's PredictedPorts (443) warm so clean circuits stay pre-built.
PREWARM_ENABLED = True
PREWARM_URL = "https://www.google.com/generate_204"
PREWARM_INTERVAL = 45

VERBOSE = True
