# caddy-repo

One [Caddy](https://caddyserver.com) for every self-hosted app on the Raspberry Pi. It gives each
app HTTPS on the home Wi-Fi, so a phone can install a PWA, and serves plain http alongside it.
The certificate is either Caddy's own local one for `.local` names, or a real Let's Encrypt one
for a name on your own domain at Porkbun (see "Use your own domain").

Apps don't publish ports themselves. They join a shared Docker network called `caddy`, and Caddy
reaches them there by a name (an alias). Each app has one file in `sites/`.

```
Caddyfile              the two certificate modes, then loads every sites/*.caddy
Dockerfile             Caddy plus the Porkbun DNS plugin
home/index.html        start page linking every app (edit the list at the bottom)
sites/sunday-prepp.caddy  https + http for Sunday Prepp, proxied to sunday-prepp:8000
RUNBOOK.md             setup overview, restarts and fixes
docker-compose.yml     the Caddy container, its ports and the shared network
.env.example           ports and host names (no secrets)
```

## Set up on the Pi

```bash
docker network create caddy   # once per Pi; skip if it already exists
git clone https://github.com/SebastianGranath/caddy-repo.git && cd caddy-repo
cp .env.example .env          # set the ports and SUNDAY_PREPP_HOST, e.g. raspberrypi.local
docker compose up -d          # the first start builds Caddy, a few minutes on the Pi
```

Pi-hole holds port 80 on the Pi, so set `CADDY_HTTP_PORT` to a free port such as 8080 (and the
same value as `SP_HTTP_PORT` in sunday-prepp's `.env`, which the printed QR codes use).

Caddy and the apps can start in any order. Until an app is up, its site answers 502.

## Trust Caddy's certificate on the phone

Only for `CADDY_TLS=tls_internal`; with your own domain the certificate is trusted already. Caddy runs its own certificate authority, kept in the `caddy_data` volume. Install its root
certificate on the phone once to avoid the browser warning:

```bash
docker compose cp caddy:/data/caddy/pki/authorities/local/root.crt ./caddy-root.crt
```

Keep the `caddy_data` volume: a new one means a new root certificate to trust on every phone.

## Use your own domain (Porkbun)

With a name on your own domain, such as `prepp.example.com`, Caddy gets a real Let's Encrypt
certificate, so no phone needs Caddy's root certificate. Caddy proves the domain is yours by
adding a DNS record through Porkbun's API (the DNS-01 challenge), so nothing on the Pi is open to
the internet. Pi-hole then points the name at the Pi on your Wi-Fi.

1. **Porkbun API key.** On porkbun.com go to Account > API Access and create a key. You get an
   API key (`pk1_...`) and a secret key (`sk1_...`). Then under Domain Management, open the
   domain's Details and turn on **API Access** for it. Keys are refused for domains without it.
2. **Pi-hole record.** In Pi-hole's admin page, open Local DNS > DNS Records (Settings > Local DNS
   Records on Pi-hole v6) and add `prepp.example.com` pointing at the Pi's IP address on your
   Wi-Fi (`hostname -I` on the Pi). Give the Pi a fixed IP in the router so the record stays right.
   The phone must use Pi-hole for DNS; if it has Private DNS (Android) or iCloud Private Relay on,
   the name won't resolve at home.
3. **caddy-repo `.env`:**

   ```
   CADDY_TLS=tls_porkbun
   PORKBUN_API_KEY=pk1_...
   PORKBUN_API_SECRET_KEY=sk1_...
   SUNDAY_PREPP_HOST=prepp.example.com
   ```

   Then `docker compose up -d --build` and watch `docker compose logs -f caddy` until it says
   `certificate obtained successfully` (usually within a minute or two).
4. **sunday-prepp `.env`:** set `SP_HOSTNAME=prepp.example.com` and
   `SP_PUBLIC_URL=https://prepp.example.com` (add `:<port>` if `CADDY_HTTPS_PORT` isn't 443), then
   `docker compose up -d` there. The Mathem sign-in returns to `SP_PUBLIC_URL`, so it follows.
5. **Phone:** open `https://prepp.example.com` and "Add to Home Screen" again. The old icon points
   at the `.local` address; your data is on the Pi, so nothing is lost.

Good to know: certificate names are public (Certificate Transparency logs), so the subdomain
becomes visible, though it only resolves on your Wi-Fi. If a phone can't use Pi-hole, you can
instead add an A record at Porkbun pointing the name at the Pi's private IP; some routers block
such answers ("DNS rebind protection"). To go back, set `CADDY_TLS=tls_internal` and the `.local`
names again.

## Pi-hole, Home Assistant and other apps on the Pi

`sites/host-apps.caddy` fronts apps that only publish a port on the Pi: Pi-hole's admin page
(port 80), Home Assistant (8123), the morning routine app (8080) and Portainer (9000). Caddy reaches them through
`host.docker.internal`, so the apps themselves stay as they are. Set `PIHOLE_HOST`,
`HOME_ASSISTANT_HOST`, `MORNING_HOST` and `PORTAINER_HOST` in `.env` and add each name to Pi-hole's Local DNS
Records, pointing at the Pi.

Home Assistant answers 400 Bad Request to proxied requests until it trusts Caddy. Newer HA
versions ignore an `http:` block in `configuration.yaml` (and show a Repair about it), so set
this in the UI: Settings > System > Network, turn on "Use X-Forwarded-For" and add the trusted
proxy `172.16.0.0/12` (Docker's networks, where Caddy's requests come from). Remove the yaml
`http:` block.

To drop one of these apps, delete its block from `sites/host-apps.caddy`; a name left empty in
`.env` stops Caddy from starting.

## Other machines on the network

`sites/lan-devices.caddy` proxies to other devices by IP, such as OctoPrint on the printer Pi
(`OCTOPRINT_HOST`, `OCTOPRINT_UPSTREAM`). Their Pi-hole records point at this Pi, where Caddy
runs, not at the device. Give the device a fixed IP in the router.

## Start page

`home/index.html` is served on `HOME_PAGE_HOST` (e.g. the bare domain) and links to every app.
Links are built from the page's own domain, so adding an app is one line in its `apps` list. It
updates on reload, no restart needed. Add the name to Pi-hole's Local DNS Records too.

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
   Add it to the start page's list in `home/index.html`.
3. Reload Caddy: `docker compose up -d --force-recreate` (needed after changing `.env`), or for a
   site file alone `docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile`.

Each app needs its own host name for this to work. With your own domain that's easy: one more
subdomain and Pi-hole record per app. With only the Pi's `.local` name, give the next app a
different https port instead, e.g. `https://raspberrypi.local:8444 { ... }`, and add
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
