# caddy-repo

One [Caddy](https://caddyserver.com) for every self-hosted app on the Raspberry Pi. It gives each
app HTTPS on the home Wi-Fi with Caddy's own local certificate (`tls internal`), so a phone can
install a PWA, and serves plain http alongside it.

Apps don't publish ports themselves. They join a shared Docker network called `caddy`, and Caddy
reaches them there by a name (an alias). Each app has one file in `sites/`.

```
Caddyfile              loads every sites/*.caddy
sites/sunday-prepp.caddy  https + http for Sunday Prepp, proxied to sunday-prepp:8000
docker-compose.yml     the Caddy container, its ports and the shared network
.env.example           ports and host names (no secrets)
```

## Set up on the Pi

```bash
docker network create caddy   # once per Pi; skip if it already exists
git clone https://github.com/SebastianGranath/caddy-repo.git && cd caddy-repo
cp .env.example .env          # set the ports and SUNDAY_PREPP_HOST, e.g. raspberrypi.local
docker compose up -d
```

Pi-hole holds port 80 on the Pi, so set `CADDY_HTTP_PORT` to a free port such as 8080 (and the
same value as `SP_HTTP_PORT` in sunday-prepp's `.env`, which the printed QR codes use).

Caddy and the apps can start in any order. Until an app is up, its site answers 502.

## Trust Caddy's certificate on the phone

Caddy runs its own certificate authority, kept in the `caddy_data` volume. Install its root
certificate on the phone once to avoid the browser warning:

```bash
docker compose cp caddy:/data/caddy/pki/authorities/local/root.crt ./caddy-root.crt
```

Keep the `caddy_data` volume: a new one means a new root certificate to trust on every phone.

## Add another app

1. In the app's `docker-compose.yml`, put the service on the `caddy` network with an alias:

   ```yaml
   services:
     web:
       networks:
         default:
         caddy:
           aliases: [my-app]
   networks:
     caddy:
       external: true
   ```

2. Add `sites/my-app.caddy` (copy `sunday-prepp.caddy`, change the host name and
   `reverse_proxy my-app:<port>`), and its host name to `.env` if you use a placeholder.
3. Reload Caddy: `docker compose up -d --force-recreate` (needed after changing `.env`), or for a
   site file alone `docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile`.

Each app needs its own host name for this to work. On a single Pi with one `.local` name, give the
next app a different https port instead, e.g. `https://raspberrypi.local:8444 { ... }`, and add
that port under `ports:` in `docker-compose.yml`.

## Move over from the Caddy inside sunday-prepp

The old Caddy lived in sunday-prepp's compose file, with its certificate authority in the volume
`sunday-prepp_caddy_data`. Copy that across so phones keep trusting the certificate:

```bash
# 1. Stop the old Caddy (the app keeps running)
cd ~/sunday-prepp && docker compose stop caddy && docker compose rm -f caddy

# 2. Start the shared network and copy the old certificate authority over
docker network create caddy
docker volume ls | grep caddy_data       # the old one is probably sunday-prepp_caddy_data
docker run --rm -v sunday-prepp_caddy_data:/from:ro -v caddy_data:/to alpine cp -a /from/. /to/

# 3. Start the new Caddy, with the same ports and host name as before
cd ~ && git clone https://github.com/SebastianGranath/caddy-repo.git && cd caddy-repo
cp .env.example .env
#    CADDY_HTTP_PORT / CADDY_HTTPS_PORT  = the old SP_HTTP_PORT / SP_HTTPS_PORT
#    SUNDAY_PREPP_HOST                   = the old SP_HOSTNAME
nano .env
docker compose up -d     # a warning that caddy_data "already exists" is expected

# 4. Update sunday-prepp (once its "Move Caddy out" PR is merged); it now joins the caddy network
cd ~/sunday-prepp && git pull && docker compose up -d --build --remove-orphans

# 5. Check, then remove the old volume once https works on the phone
curl -k https://$(hostname).local/api/health   # add :<port> if https isn't on 443
docker volume rm sunday-prepp_caddy_data
```
