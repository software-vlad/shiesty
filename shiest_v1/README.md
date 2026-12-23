# Shiesty Tor Tunnel API

A high-performance  Proxy service that routes your HTTP/HTTPS requests through multiple Tor circuits for maximum anonymity and IP diversity.

## Quick Start

**Base URL:** `http://localhost:8888`

Route any request through Tor by prefixing the target URL with `/tor/`:

```bash
# Basic GET request
curl http://localhost:8888/tor/api.ipify.org

# HTTPS endpoint
curl http://localhost:8888/tor/https://api.example.com/data
```

## Usage

### Making Requests

Send requests to: `http://localhost:8888/tor/{TARGET_URL}`

- **Method:** Any HTTP method (GET, POST, PUT, DELETE, etc.)
- **Headers:** Pass-through to target (automatically adds Chrome-like headers)
- **Body:** Supported for POST/PUT/PATCH requests

### Chat/API Examples

**OpenAI-compatible API:**
```bash
curl -X POST http://localhost:8888/tor/https://api.openai.com/v1/chat/completions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer YOUR_API_KEY" \
  -d '{
    "model": "gpt-4",
    "messages": [{"role": "user", "content": "Hello!"}]
  }'
```

**Generic JSON API:**
```bash
curl -X POST http://localhost:8888/tor/https://api.example.com/chat \
  -H "Content-Type: application/json" \
  -d '{"message": "test", "user_id": "123"}'
```

**With Query Parameters:**
```bash
curl "http://localhost:8888/tor/https://api.example.com/search?q=test&limit=10"
```

### Response Headers

Each response includes custom headers for debugging:

- `X-Exit-IP` - The Tor exit node IP used
- `X-Tor-Port` - The SOCKS port that handled the request
- `X-Latency` - Request latency in seconds

```bash
curl -I http://localhost:8888/tor/api.ipify.org
# Returns: X-Exit-IP: 185.220.xxx.xxx
```

## Health Check

Monitor service statistics:

```bash
curl http://localhost:8888/health
```

**Response:**
```json
{
  "total": 1250,
  "success": 1189,
  "failed": 61,
  "unique_ips_total": 847,
  "unique_ips_recent_200": 192,
  "diversity_recent_%": "96.0",
  "success_rate_%": "95.1",
  "req_per_sec": "12.45",
  "retries": 142,
  "bytes": 45289012
}
```

## Integration Examples

### Python (requests)
```python
import requests

proxied_url = "http://localhost:8888/tor/https://api.example.com/endpoint"
response = requests.post(
    proxied_url,
    json={"message": "Hello"},
    headers={"Authorization": "Bearer TOKEN"}
)
print(response.json())
```

### JavaScript (fetch)
```javascript
const response = await fetch('http://localhost:8888/tor/https://api.example.com/data', {
  method: 'POST',
  headers: {'Content-Type': 'application/json'},
  body: JSON.stringify({message: 'test'})
});
const data = await response.json();
```

### cURL for Chat Messages
```bash
# Send chat message through Tor
curl -X POST http://localhost:8888/tor/https://chat-api.example.com/send \
  -H "Content-Type: application/json" \
  -d '{
    "chat_id": "abc123",
    "message": "This message sent through Tor",
    "timestamp": 1699999999
  }'
```

## Features

- **Random Circuit Selection** - Each request uses a different Tor circuit
- **High IP Diversity** - 95%+ unique exit IPs across recent requests
- **Automatic Retries** - Failed requests retry with different circuits
- **Full Response Support** - Handles streaming, large payloads, and binary data
- **Header Pass-through** - Your custom headers are preserved

## Notes

- Service runs on `localhost:8888` by default
- Requests may take 2-10 seconds due to Tor routing
- Large file downloads supported (increased timeouts)
- SSL/TLS handled automatically

---

**Health endpoint:** `GET /health`  
**Tunnel endpoint:** `ANY /tor/{url}`
