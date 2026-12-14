# Runbook

## Setup (Pi 192.168.1.101)

| Name | Goes to | Runs as |
|---|---|---|
| vtlabs.eu | start page, `home/index.html` | Caddy itself |
| prepp.vtlabs.eu | `sunday-prepp:8000` on the `caddy` network | `~/sunday-prepp` |
| pihole.vtlabs.eu | host port 80 (`/admin`) | `pihole` container |
| ha.vtlabs.eu | host port 8123 | `homeassistant` (host network) |
| morning.vtlabs.eu | host port 8080 | `mornings` container |
| print.vtlabs.eu | 192.168.1.25:80 (OctoPi haproxy) | printer Pi |
| portainer.vtlabs.eu | host port 9000 | `portainer` container |

- Caddy (`~/caddy-repo`) listens on 443 (https) and 8081 (http, for printed QR codes). Pi-hole keeps 80 and 53.
- Certificates come from Let's Encrypt over Porkbun DNS (`CADDY_TLS=tls_porkbun`); nothing is open to the internet.
- The names only resolve at home: Pi-hole > Local DNS Records point each name at 192.168.1.101.
- Settings live in `~/caddy-repo/.env` (host names, Porkbun keys) and `~/sunday-prepp/.env` (`SP_HOSTNAME`, `SP_PUBLIC_URL`, `SP_HTTP_PORT=8081`).
- Certificates are in the `caddy_data` volume. Don't delete it.

## Restart

```bash
cd ~/caddy-repo && docker compose restart                 # quick restart
cd ~/caddy-repo && docker compose up -d --build --force-recreate   # after git pull or .env change
cd ~/caddy-repo && docker compose logs --tail 50 caddy     # what went wrong
cd ~/sunday-prepp && docker compose up -d --build          # the app
docker network create caddy                                # if "network caddy not found"
```

## Problems and fixes

| Symptom | Fix |
|---|---|
| Name doesn't load at all | Device isn't using Pi-hole for DNS: `nslookup prepp.vtlabs.eu` should give 192.168.1.101. Turn off Private DNS (Android) / iCloud Private Relay. Check the Pi-hole record. |
| `.local` names don't open on PC or Android | They often don't resolve there. Use the vtlabs.eu names. |
| Old settings still active after `git pull` or `.env` edit | `docker compose up -d --build --force-recreate` (a plain `up -d` can keep the old container). |
| Certificate error, logs show Let's Encrypt 404 or DNS errors | Often temporary: Caddy retries by itself, wait a few minutes. Check API Access is on for vtlabs.eu at Porkbun and the keys in `.env`. Porkbun's parking records must stay deleted. |
| Home Assistant: 400 Bad Request | HA must trust Caddy: Settings > System > Network, "Use X-Forwarded-For" on, trusted proxy `172.16.0.0/12`. Not in `configuration.yaml`: newer HA ignores its `http:` block. |
| 502 Bad Gateway | The app behind it is down: `docker ps`, then start it. For prepp, check the app is on the `caddy` network: `docker network inspect caddy`. |
| Caddy won't start: "address already in use" | Something else took 443 or 8081: `sudo ss -tlnp \| grep -E ':(443\|8081) '`. |
| Caddy won't start: Caddyfile error | A host name in `.env` is empty, or a typo in `sites/`. Logs name the line. |
| Pi's IP changed | Give it a fixed IP in the router, update the Pi-hole records. |
| Start page shows an old list | Edit `home/index.html`, `git pull` on the Pi, reload the page. No restart needed. |
| print.vtlabs.eu: 502 | Printer Pi off or its IP changed: `curl -sI http://192.168.1.25` from the main Pi. Give it a fixed IP in the router. |
| A name opens Pi-hole's 404 page, or "Not secure" | The browser tried `http://` on port 80. Type `https://`, or give Caddy port 80 (Pi-hole web UI on 8082, `CADDY_HTTP_PORT=80`) so http redirects to https. |
