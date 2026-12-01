# Resolution: [Research] Cloudflare proxied HTTPS/WSS (Full Strict, Tunnel vs. Origin CA + reverse proxy), WebSocket idle timeouts, and Nakama CORS (#57)

- **Parent Map:** [Map: Ansible Deployment & Infrastructure (snackpack.games + Cloudflare + AWS)](https://github.com/snackpackgames/ansible/issues/55) (`#55`)
- **Ticket:** [[Research] Cloudflare proxied HTTPS/WSS (Full Strict, Tunnel vs. Origin CA + reverse proxy), WebSocket idle timeouts, and Nakama CORS](https://github.com/snackpackgames/ansible/issues/57) (`#57`)
- **Resolved:** 2026-12-01
- **Target Backend Verified:** `heroiclabs/nakama:3.26.0` (pinned in `server/Dockerfile`), `heroiclabs/nakama-godot` (Godot 4 WebGL2 + mobile client)
- **Related Prior Resolution:** [`0003-godot4-webgl2-nakama-websocket-auth.md`](0003-godot4-webgl2-nakama-websocket-auth.md) (`#3`)

---

## Executive Summary

| Area | Verified Finding / Recommended Baseline | Key Constraint / Action Item |
| :--- | :--- | :--- |
| **Origin Ingress & TLS** | **Cloudflare Tunnel (`cloudflared`)** co-located with Nakama (primary recommendation) vs. **Caddy/Nginx + Cloudflare Origin CA (15-yr cert) + AWS SG allowlist + Authenticated Origin Pulls (mTLS)** | Both patterns are **$0 on Cloudflare Free** and support **Full (Strict)** zone SSL. `cloudflared` requires **zero open inbound AWS ports** (outbound UDP/TCP `7844` only) and zero Origin CA / SG IP-sync maintenance; direct IP + Caddy avoids the `cloudflared` daemon hop and adds native local `header_down` CORS rewriting. |
| **Tunnel & Edge-to-Origin HTTP/WS** | Keep `http2Origin: false` (default HTTP/1.1) on the `cloudflared` ingress rule pointing to `http://nakama:7350` (or `http://127.0.0.1:7350`) | WebSockets (`/ws`) and REST (`/v2/*`) work natively through Cloudflare Tunnel on standard `http://`/`https://` service URLs (never `ws://`). Zone SSL/TLS stays **Full (Strict)** without breaking loopback `http://` tunnel origins. |
| **WebSocket Idle Timeout vs. Nakama Heartbeats** | **Nakama 3.26.0 defaults already defeat Cloudflare's ~100s idle timeout** (`socket.ping_period_ms: 15000`, `socket.pong_wait_ms: 25000`) | Cloudflare Free/Pro/Business enforces a fixed **~100s** WebSocket idle timeout (Enterprise-only to change). Nakama proactively sends RFC 6455 Ping (`0x9`) frames every **15s** and browsers/Godot `WebSocketPeer` auto-reply with Pong (`0xA`), keeping connections alive ~6× faster than 100s. If Nginx is ever placed in front of Nakama, raise `proxy_read_timeout` above its **60s** default. |
| **CORS & Preflight (`:7350`)** | Nakama 3.26.0 hardcodes `Access-Control-Allow-Origin: *` and `Access-Control-Allow-Headers: Authorization, Content-Type, User-Agent` in `server/api.go` | Works **out of the box** for browser `nakama-godot` (`Basic` server key + `Bearer` JWT without cookies). **Never append** a second `Access-Control-Allow-Origin` header in Cloudflare/Caddy/Nginx (browsers reject duplicate CORS headers). If restricting origins to `https://ansible.snackpack.games` (+ `*.pages.dev` previews), **overwrite/replace** the header (`Set static`/`Set dynamic` in Cloudflare Transform Rules, `header_down` in Caddy, or `proxy_hide_header` in Nginx) and emit `Vary: Origin`. |
| **Private Admin Console (`:7351`) & DB (`:5432`)** | Bind Console to `127.0.0.1:7351` (never `0.0.0.0`) + **AWS SSM Session Manager** (`AWS-StartPortForwardingSession`), or separate hostname via **Cloudflare Tunnel + Cloudflare Access** (Free up to 50 users); keep PostgreSQL `:5432` strictly private (SSM-only if ever tunneled) | Current repo `docker-compose.yml` publishes `5432`, `7349`, `7350`, `7351` on `0.0.0.0` for local dev—must use a separate production Compose override with zero public host binds for DB/Console/gRPC. |
| **Nakama 3.26.0 Production Secrets & Config Audit** | Override all **7 startup-warned defaults** (`socket.server_key`, `session.encryption_key`, `session.refresh_encryption_key`, `runtime.http_key`, `console.signing_key`, `console.username`, `console.password`) + fix `session.refresh_token_expiry_sec` | **Repo bug caught:** `docker-compose.yml` sets `--session.token_expiry_sec 7200` (2h) while leaving `session.refresh_token_expiry_sec` at Nakama's `3600` (1h) default—so refresh tokens expire *before* access tokens! Production must set `refresh_token_expiry_sec >> token_expiry_sec` and `logger.level: INFO`. |

---

## 1. Origin Ingress & Full (Strict) TLS Patterns

### Side-by-Side Comparison

| Dimension | Option A: Cloudflare Tunnel (`cloudflared`) | Option B: Direct Public IP + Caddy/Nginx + Origin CA + AWS SG Allowlist |
| :--- | :--- | :--- |
| **Cloudflare Free-tier availability** | **Yes ($0).** Up to **1,000 tunnels** per account, up to **25 replicas** per tunnel (`4` outbound connections per replica across >=2 Cloudflare PoPs = up to 100 connector connections; multiplexes arbitrary end-user requests). | **Yes ($0).** Cloudflare Origin CA certificates (valid up to **15 years**), `Full (strict)` SSL mode, and Global Authenticated Origin Pulls (mTLS) are all included on Free. |
| **Inbound AWS Security Group ports** | **Zero (`0` inbound ports open).** `cloudflared` initiates outbound-only encrypted connections on **UDP/TCP port `7844`** (`--protocol=auto` prefers QUIC over UDP `7844`, falls back to HTTP/2 over TCP `7844`). Works even without a public IPv4 Elastic IP (if NAT/VPC egress exists) or with a locked-down SG on a public subnet. | **Inbound TCP `443` open** (avoid `80` by enabling Cloudflare *Always Use HTTPS*), restricted to Cloudflare's published IP ranges: **15 IPv4 CIDRs + 7 IPv6 CIDRs** (`https://www.cloudflare.com/ips/`). Fits inside AWS VPC Security Group's default **60 inbound rules** quota (tracked separately for IPv4/IPv6), but requires automation to avoid drift if Cloudflare updates ranges. |
| **Origin bypass protection** | **Intrinsic.** Origin IP is never published in DNS and accepts zero public inbound TCP/UDP connections; other Cloudflare tenants cannot point DNS at your origin. | **Requires defense-in-depth.** IP allowlisting alone does *not* block another Cloudflare tenant from routing their domain to your exposed IP; must enable **Authenticated Origin Pulls (mTLS)** (ideally Zone/Per-Hostname custom cert) in Caddy/Nginx to enforce origin-side client cert verification. |
| **Full (Strict) TLS interaction** | Client → Cloudflare edge uses Universal SSL (TLS 1.3); Cloudflare edge → `cloudflared` uses an authenticated encrypted tunnel; `cloudflared` → local Nakama (`http://nakama:7350` or `http://127.0.0.1:7350`) stays strictly on loopback/Docker bridge. **Zone SSL/TLS mode remains `Full (strict)`** globally without breaking tunnel `http://` local routes (zone SSL mode only governs public internet origin connections). | Zone SSL/TLS **must** be set to **Full (strict)**. Caddy or Nginx terminates TLS on `:443` using a **Cloudflare Origin CA certificate** (RSA/ECC, valid up to 15 years—no Let's Encrypt ACME port-80/DNS renewal churn; trusted exclusively by Cloudflare edge, not public browsers). |
| **WebSocket (`/ws`) & REST (`/v2/*`) behavior** | **Native out of the box.** Standard `http://nakama:7350` ingress rule automatically proxies both REST (`/v2/*`, `/v2/rpc/*`) and HTTP `101 Switching Protocols` WebSocket upgrades (`/ws`). Do **not** specify `ws://` in `service`. | **Caddy v2:** `reverse_proxy nakama:7350` natively handles REST and WebSockets with zero extra directives.<br>**Nginx:** Strips hop-by-hop headers by default—must explicitly set `proxy_http_version 1.1`, `Upgrade`, `Connection`, and raise `proxy_read_timeout` above `60s`. |
| **HTTP/2 & HTTP/3 edge-to-origin nuances** | Client → Cloudflare automatically negotiates HTTP/2 and HTTP/3 (QUIC). `cloudflared` → local origin defaults to **`http2Origin: false` (HTTP/1.1)**—**keep this `false`** for Nakama (`:7350`), because Nakama's `/ws` uses RFC 6455 HTTP/1.1 upgrade over plain loopback HTTP. If QUIC UDP `7844` exhibits packet-loss-induced `1006` WebSocket drops, force `--protocol http2` (TCP `7844`). | Client → Cloudflare uses HTTP/2/3; Cloudflare → Caddy/Nginx uses HTTP/1.1 for WebSocket handshakes and HTTP/1.1 or HTTP/2 for REST. No `cloudflared` UDP/QUIC tunnel leg to debug. |
| **Operational complexity & failure modes** | **Lowest ops footprint:** No Caddy/Nginx process, no Origin CA key rotation, no SG IP-list sync, no mTLS config.<br>**Failure modes:** `cloudflared` container crash/restart (mitigate with `restart: unless-stopped` or 2 replicas); config drift if edited manually in Zero Trust dashboard (mitigate via Git-managed `config.yml` or Terraform). | **Moderate ops footprint:** Manage reverse-proxy config, Origin CA cert/key secrets, Cloudflare IP-range SG sync, and Authenticated Origin Pulls CA.<br>**Advantage:** Eliminates `cloudflared` daemon dependency, slightly lower tail latency, and gives Caddy direct local `header_down` control over Nakama's CORS headers. |

---

## 2. Cloudflare Proxied WebSocket (`/ws`) Idle Timeout vs. Nakama 3.26.0 Heartbeats

### Cloudflare WebSocket Platform Limits & Timeouts
1. **Free-tier support:** Proxied WebSockets are enabled on **all Cloudflare plans (including Free)** via **Network → WebSockets**.
2. **Concurrent connection guidelines (Free plan):** Cloudflare classifies Free-plan WebSocket volume as **"Low"** without a hard numeric cap; occasional spikes are permitted while sustained high-volume concurrent WebSockets prompt a tier upgrade. Ansible's transport split (`#3`: stateless HTTPS RPCs for turn/expedition gameplay + `NakamaSocket` for push/presence) keeps WebSocket throughput low.
3. **~100-second idle timeout:** Fixed across **Free, Pro, and Business** plans (Enterprise-only to customize). Any proxied WebSocket with ~100s of zero data or Ping/Pong frames is closed by Cloudflare.

### Nakama 3.26.0 Exact Default Socket Parameters (`server/config.go` → `NewSocketConfig()`)

| Config Flag (`config.yml` / CLI) | Exact Default (`v3.26.0`) | Role & Behavior |
| :--- | :--- | :--- |
| `socket.ping_period_ms` | **`15000`** (15s) | Interval at which Nakama writes RFC 6455 **`Ping` (`0x9`)** frames to the client. Startup validation rejects `ping_period_ms >= pong_wait_ms`. |
| `socket.pong_wait_ms` | **`25000`** (25s) | `SetReadDeadline` waiting for client **`Pong` (`0xA`)** or inbound traffic. |
| `socket.ping_backoff_threshold` | **`20`** | Resets ping timer every 20 inbound messages during bursts; idle connections still ping strictly every 15s. |
| `socket.read_timeout_ms` / `write_timeout_ms` | **`10000`** (10s) | HTTP/REST timeouts on `:7350`. |
| `socket.idle_timeout_ms` | **`60000`** (60s) | Underlying HTTP keep-alive idle timeout. |
| `socket.write_wait_ms` | **`5000`** (5s) | Per-frame WebSocket write deadline. |
| `socket.outgoing_queue_size` | **`64`** | Per-session outbound message buffer cap. |
| `socket.max_message_size_bytes` / `max_request_size_bytes` | **`4096`** / **`262144`** | 4 KB WS frame / 256 KB HTTP body limit. |

### Verdict & `nakama-godot` Browser Behavior
- **Nakama 3.26.0 defaults already defeat Cloudflare's ~100s timeout (~6.6× margin).**
- Per RFC 6455 §5.5.2–5.5.3, browsers automatically reply with `Pong` (`0xA`) to Nakama's 15s `Ping` (`0x9`) frames. Godot 4's `WebSocketPeer.heartbeat_interval` defaults to `0.0` and has no effect on Web exports, so server-initiated pings are the right mechanism.
- Background browser tabs still pause `_process()` / `WebSocketPeer.poll()`, so `NakamaClientAdapter`'s resume-reconnect backoff (`#3` / `#48`) remains mandatory.
- If Nginx is ever used, raise `proxy_read_timeout` above its **60s** default (e.g., `3600s`).

---

## 3. CORS & Preflight Handling for Browser `nakama-godot`

Verified directly in `heroiclabs/nakama` `server/api.go`:
- Nakama 3.26.0 wraps its gRPC-Gateway HTTP router (`/v2/*`, `/v2/rpc/*`) with `gorilla/handlers.CORS`:
  - `AllowedOrigins`: `["*"]` (hardcoded, not configurable via `config.yml`)
  - `AllowedHeaders`: `["Authorization", "Content-Type", "User-Agent"]`
  - `AllowedMethods`: `GET, HEAD, POST, PUT, DELETE`
- **Why it works out of the box:** `nakama-godot` sends explicit `Authorization: Basic ...` and `Authorization: Bearer ...` headers without browser cookies (`credentials != include`), so `*` + explicit `Authorization` is valid per Fetch/CORS spec.
- **Duplicate header trap:** Never *append* a second `Access-Control-Allow-Origin` header in Cloudflare/Caddy/Nginx — browsers reject duplicate values.
- **Options for Grilling `#61`:**
  1. **Pass-through (Simplest):** Leave Nakama's built-in `*` CORS untouched (works for `ansible.snackpack.games`, PR previews, and local dev; zero cookie/CSRF risk since auth is Bearer JWT).
  2. **Strict Origin Allowlist via Cloudflare Response Header Transform Rules (Free: 10 rules, no regex):** Use **Set dynamic** `Access-Control-Allow-Origin` = `http.request.headers["origin"][0]` + **Set static** `Vary` = `Origin` for `https://ansible.snackpack.games` (and `ends_with` preview suffix if needed), plus a second rule to **Remove** `Access-Control-Allow-Origin` for all other origins.
  3. **Strict Origin Allowlist at Caddy/Nginx (Option B only):** Caddy `header_down` (replace, no `+`) or Nginx `proxy_hide_header` + `add_header ... always`.
- **`/ws` upgrades:** WebSockets do not issue `OPTIONS` preflights; Nakama authenticates `/ws?token=<jwt>` via query JWT. `cloudflared` and Caddy forward `Upgrade`/`Connection` natively; Nginx requires explicit `proxy_http_version 1.1` + `Upgrade`/`Connection` directives.

---

## 4. Private Admin Console (`:7351`) & Nakama 3.26.0 Production Security Hygiene

- **Zero-Public-Exposure Patterns:**
  - **Pattern 1 (Recommended baseline):** Bind Nakama Console strictly to `127.0.0.1:7351` (and PostgreSQL to internal Docker network / `127.0.0.1:5432`) and access via **AWS SSM Session Manager** (`AWS-StartPortForwardingSession`) — zero public DNS record, zero open ports, IAM + CloudTrail audited.
  - **Pattern 2 (Optional browser access):** Separate hostname `console.ansible.snackpack.games` via `cloudflared` gated by **Cloudflare Access** (Free up to 50 users). Never expose PostgreSQL `:5432` this way.
- **7 Mandatory Non-Default Nakama 3.26.0 Secrets (`server/config.go` startup warnings):**
  1. `socket.server_key` (default `"defaultkey"` — client-embedded public key, must be unique per env)
  2. `session.encryption_key` (default `"defaultencryptionkey"` — server-private 32+ bytes)
  3. `session.refresh_encryption_key` (default `"defaultrefreshencryptionkey"` — server-private 32+ bytes)
  4. `runtime.http_key` (default `"defaulthttpkey"` — server-private)
  5. `console.signing_key` (default `"defaultsigningkey"` — server-private)
  6. `console.username` (default `"admin"` — non-default)
  7. `console.password` (default `"password"` — high-entropy >=20 chars)
- **Live Repo Bug Caught (`docker-compose.yml`):** Sets `--session.token_expiry_sec 7200` (2h) while leaving `session.refresh_token_expiry_sec` at Nakama's `3600` (1h) default — refresh tokens expire *before* access tokens! Production must set `session.refresh_token_expiry_sec >> session.token_expiry_sec` (e.g., `token_expiry_sec: 3600`, `refresh_token_expiry_sec: 2592000` [30 days]), rotate DB password, and set `logger.level: INFO`.

---

## 5. Downstream Decision Implications for Grilling Ticket `#61`

1. Lock **Cloudflare Tunnel (`cloudflared`)** (`http2Origin: false`, zero inbound AWS ports) vs. **Caddy + Origin CA + SG Allowlist + Authenticated Origin Pulls (mTLS)**.
2. Lock **CORS pass-through (`*`)** vs. **Cloudflare Transform Rule strict origin allowlist** (and coordinate with PR preview origin policy from `#59`).
3. Lock **Admin Console (`:7351`) access**: AWS SSM Session Manager port-forwarding (zero DNS) vs. Cloudflare Access on `console.ansible.snackpack.games`.
4. Mandate overriding all **7 Nakama production secrets** (stored in AWS SSM Parameter Store `SecureString`) and fixing `session.refresh_token_expiry_sec > session.token_expiry_sec` + `logger.level: INFO`.

---

## 6. Primary Sources Cited

- Cloudflare Docs — *Cloudflare Tunnel Overview, Origin Configuration & Firewall Ports*: https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/ , https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/configure-tunnels/origin-configuration/ , https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/deploy-tunnels/tunnel-with-firewall/
- Cloudflare Docs — *SSL Full (strict), Origin CA, Authenticated Origin Pulls, IP Ranges*: https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/ , https://developers.cloudflare.com/ssl/origin-configuration/origin-ca/ , https://developers.cloudflare.com/ssl/origin-configuration/authenticated-origin-pull/ , https://www.cloudflare.com/ips/
- Cloudflare Docs — *WebSockets, Response Header Transform Rules, Zero Trust Free Plan*: https://developers.cloudflare.com/network/websockets/ , https://developers.cloudflare.com/rules/transform/response-header-modification/ , https://www.cloudflare.com/plans/zero-trust-services/
- Heroic Labs — *Nakama `v3.26.0` Configuration & Source (`config.go`, `api.go`, `session_ws.go`)*: https://heroiclabs.com/docs/nakama/getting-started/configuration/ , https://github.com/heroiclabs/nakama/blob/v3.26.0/server/config.go , https://github.com/heroiclabs/nakama/blob/v3.26.0/server/api.go , https://github.com/heroiclabs/nakama/blob/v3.26.0/server/session_ws.go
- Caddy v2 (`reverse_proxy`), NGINX WebSocket Proxying, AWS VPC Quotas, AWS SSM Session Manager Port Forwarding, Godot `WebSocketPeer`, RFC 6455 §5.5.2, MDN CORS: https://caddyserver.com/docs/caddyfile/directives/reverse_proxy , https://nginx.org/en/docs/http/websocket.html , https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html , https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-sessions-start.html , https://docs.godotengine.org/en/stable/classes/class_websocketpeer.html , https://datatracker.ietf.org/doc/html/rfc6455#section-5.5.2 , https://developer.mozilla.org/en-US/docs/Web/HTTP/CORS
