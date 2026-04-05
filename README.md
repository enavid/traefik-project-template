# traefik-modular

> A modular Traefik v3 reverse proxy template for Docker.  
> One config file per service. No label clutter. Built-in SSL, security headers, rate limiting, and a live dashboard.

---

## Why Traefik instead of Nginx?

| | Nginx | Traefik |
|---|---|---|
| Config per service | Edit `nginx.conf`, reload | Drop a file in `conf.d/`, done |
| Reload after change | `nginx -s reload` required | **Hot-reload, zero downtime** |
| WebSocket support | Manual `Upgrade` headers | Automatic |
| SSL management | Manual cert copy + config | Built-in Let's Encrypt or manual certs |
| Dashboard / UI | None (third-party only) | **Built-in live dashboard** |
| Docker awareness | None | Reads container labels natively |
| Learning curve | Low | Low–Medium |
| Performance | Excellent | Excellent |

**Short answer:** Traefik was built for Docker. Adding a new service takes one file and zero restarts.

---

## Dashboard

Traefik ships with a built-in web UI at `https://localhost` (local-only, never exposed to the internet).

**What you can see in the dashboard:**

- All active **routers** and their rules
- All **services** and their backend URLs
- All **middlewares** attached to each route
- **TLS** certificate status per domain
- **Health** of each upstream service
- **Entrypoints** (ports) Traefik is listening on
- Real-time **error** and **warning** indicators

To open it, SSH into your server and use a tunnel:

```bash
ssh -L 8443:localhost:443 user@your-server-ip
```

Then open `https://localhost:8443` in your browser. Accept the self-signed cert warning (localhost has no valid cert).

---

## Project Structure

```
traefik-modular/
├── docker-compose.yml        # Traefik + Certbot + Socket Proxy
├── traefik.yml               # Static configuration (entrypoints, providers, TLS)
├── .env.example              # All environment variables documented
├── .gitignore                # Prevents committing certs and secrets
│
├── certs/                    # Your SSL certificates go here
│   ├── fullchain.pem
│   └── privkey.pem
│
├── certbot/                  # Let's Encrypt data (auto-managed)
│   ├── conf/
│   └── www/
│
├── conf.d/                   # Dynamic config — one file per service
│   ├── middlewares.yml       # Shared: security headers, rate limit, auth, compression
│   ├── dashboard.yml         # Traefik dashboard (localhost only)
│   ├── tls.yml               # TLS options + multi-cert management
│   └── templates/            # Copy one of these to add a new service
│       ├── simple-http.yml          # Any basic HTTP service
│       ├── websocket.yml            # Mattermost, Rocket.Chat, realtime apps
│       ├── jitsi.yml                # Jitsi Meet (multi-path WebSocket)
│       ├── protected-service.yml    # Grafana, Adminer, Portainer
│       └── multi-domain.yml         # www + non-www, domain aliases
│
└── scripts/
    ├── init-cert.sh          # Obtain initial SSL certificate
    └── renew-cert.sh         # Manual renewal trigger (also runs via cron)
```

---

## Getting Started

### 1. Create the shared Docker network
```bash
docker network create proxy
```

### 2. Configure environment
```bash
cp .env.example .env
nano .env   # set TZ, CERTBOT_EMAIL, versions
```

### 3. Add your SSL certificate
```bash
mkdir -p certs
cp /path/to/fullchain.pem ./certs/
cp /path/to/privkey.pem ./certs/
chmod 600 ./certs/privkey.pem
```

Or use Let's Encrypt (see SSL section below).

### 4. Start
```bash
docker compose up -d
```

### 5. Open the dashboard
```bash
# From your local machine:
ssh -L 8443:localhost:443 user@your-server-ip

# Then open in browser:
https://localhost:8443
```

---

## Adding a New Service

```bash
# Pick the right template
cp conf.d/templates/simple-http.yml conf.d/gitea.yml

# Edit domain and backend URL
nano conf.d/gitea.yml
```

Traefik watches `conf.d/` and picks up changes instantly. **No restart needed.**

### Example: Adding Gitea

```yaml
# conf.d/gitea.yml
http:
  routers:
    gitea:
      rule: "Host(`git.example.com`)"
      entryPoints:
        - websecure
      service: gitea
      middlewares:
        - rate-limit@file
        - secure-headers@file
        - compress@file
      tls: {}

  services:
    gitea:
      loadBalancer:
        servers:
          - url: "http://gitea:3000"
        passHostHeader: true
```

---

## Connecting Existing Projects

Add the `proxy` network to any `docker-compose.yml`:

```yaml
services:
  myapp:
    networks:
      - proxy        # connect to Traefik
      - internal     # keep internal traffic separate

networks:
  proxy:
    external: true   # the shared Traefik network
  internal:
    driver: bridge
```

Then create a file in `conf.d/` — that's it.

---

## SSL Certificates

### Option A: Manual (you already have certs)
Copy `fullchain.pem` and `privkey.pem` into `./certs/`. Done.

### Option B: Let's Encrypt

**Get initial certificate:**
```bash
chmod +x scripts/init-cert.sh

# Email is read from .env (CERTBOT_EMAIL)
./scripts/init-cert.sh chat.example.com
```

**Automatic renewal** is already running via the Certbot container (checks every 12h).

**Manual renewal:**
```bash
./scripts/renew-cert.sh
```

**Cron-based renewal (alternative):**
```bash
crontab -e
0 3 * * * /path/to/traefik-modular/scripts/renew-cert.sh >> /var/log/cert-renew.log 2>&1
```

---

## Available Middlewares

Defined in `conf.d/middlewares.yml`. Reference them in any service config as `name@file`.

| Middleware | What it does |
|---|---|
| `secure-headers@file` | XSS protection, HSTS, referrer policy, strips `Server` header |
| `secure-headers-strict@file` | Same + Content-Security-Policy + Permissions-Policy |
| `compress@file` | gzip compression (excludes SSE streams) |
| `rate-limit@file` | 100 req/s average, burst 50 — for public services |
| `rate-limit-strict@file` | 10 req/s average, burst 5 — for admin/auth endpoints |
| `basic-auth@file` | Username/password prompt (reads from `conf.d/.htpasswd`) |
| `ip-whitelist@file` | Allow only private IP ranges |
| `redirect-www@file` | Permanently redirects `www.` to bare domain |

### Generate a password for basic-auth
```bash
echo $(htpasswd -nb admin yourpassword) | sed -e s/\\$/\\$\\$/g > ./conf.d/.htpasswd
```

---

## Security Notes

- **Docker socket** is never mounted directly into Traefik. A `socket-proxy` sits in between and allows read-only access to container metadata only.
- **Dashboard** is bound to `localhost` only and filtered by IP allowlist — it is never reachable from the public internet.
- **TLS 1.0 and 1.1** are disabled. Only TLS 1.2+ with strong cipher suites.
- **`privkey.pem`** should always be `chmod 600`.
- **`conf.d/.htpasswd`** and **`certs/`** are in `.gitignore` — never commit them.

---

## Environment Variables Reference

| Variable | Default | Description |
|---|---|---|
| `TRAEFIK_VERSION` | `v3.6` | Traefik Docker image tag |
| `CERTBOT_VERSION` | `v3.3.0` | Certbot Docker image tag |
| `TRAEFIK_LOG_LEVEL` | `INFO` | Log verbosity: DEBUG / INFO / WARN / ERROR |
| `TZ` | `UTC` | Timezone for containers |
| `CERTBOT_EMAIL` | — | Email for Let's Encrypt notifications |
