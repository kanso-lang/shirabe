#!/bin/sh
# Run as root from the release directory before the app starts, by
# `ExecStartPre=+` in shirabe.service. The site's address is deploy/domain.
# Caddy serves the app there, with a certificate it fetches itself, and
# sends `www.` and the server's sslip.io name to it. The app is told the
# same address, which its mail links and its passkeys are made for. Caddy
# is reloaded only when its configuration changed.
#
# The SHIRABE_SITE_* variables are for deploy/site_test.sh.
set -eu
caddyfile=${SHIRABE_SITE_CADDYFILE:-/etc/caddy/Caddyfile}
env=${SHIRABE_SITE_ENV:-/etc/shirabe/site.env}
reload=${SHIRABE_SITE_RELOAD:-systemctl reload caddy}
domain=$(tr -d ' \n' < deploy/domain)
if [ -z "${SHIRABE_SITE_SSLIP:-}" ]; then
  ip=$(curl -sf -m 5 http://169.254.169.254/hetzner/v1/metadata/public-ipv4 || true)
  sslip=$(printf %s "$ip" | tr . -).sslip.io
else
  sslip=$SHIRABE_SITE_SSLIP
fi
others="www.$domain"
[ "$sslip" = ".sslip.io" ] || others="$others, $sslip"
wanted=$(mktemp)
trap 'rm -f "$wanted"' EXIT
printf '%s {\n  reverse_proxy 127.0.0.1:3000\n}\n\n%s {\n  redir https://%s{uri} permanent\n}\n' \
  "$domain" "$others" "$domain" > "$wanted"
if ! cmp -s "$wanted" "$caddyfile"; then
  cp "$wanted" "$caddyfile"
  $reload
  echo "shirabe site: Caddy serves $domain"
fi
printf 'SENRO_URL=https://%s\n' "$domain" > "$env"
