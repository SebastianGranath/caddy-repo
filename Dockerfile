# Caddy with the Porkbun DNS plugin, for real certificates on your own domain.
# Both images are multi-arch, so this builds natively on the Pi 5 (arm64).
# The plugin does nothing unless CADDY_TLS=tls_porkbun is set in .env.
FROM caddy:2-builder AS builder
RUN xcaddy build --with github.com/caddy-dns/porkbun

FROM caddy:2-alpine
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
