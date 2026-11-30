#!/bin/sh
# The site's address reaches Caddy and the app, and Caddy is reloaded only
# when its configuration changed. Run from the repository's root:
#
#   sh deploy/site_test.sh
set -eu
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
export SHIRABE_SITE_CADDYFILE="$t/Caddyfile" SHIRABE_SITE_ENV="$t/site.env"
export SHIRABE_SITE_SSLIP=1-2-3-4.sslip.io
printf 'echo reloaded >> %s/reloads\n' "$t" > "$t/reload"
export SHIRABE_SITE_RELOAD="sh $t/reload"
domain=$(tr -d ' \n' < deploy/domain)
sh deploy/site.sh > /dev/null
sh deploy/site.sh > /dev/null
want="$domain {
  reverse_proxy 127.0.0.1:3000
}

www.$domain, 1-2-3-4.sslip.io {
  redir https://$domain{uri} permanent
}"
[ "$(cat "$t/Caddyfile")" = "$want" ] || fail "Caddy is told $(cat "$t/Caddyfile")"
[ "$(cat "$t/site.env")" = "SENRO_URL=https://$domain" ] || fail "the app is told $(cat "$t/site.env")"
[ "$(wc -l < "$t/reloads")" -eq 1 ] || fail "Caddy was reloaded $(wc -l < "$t/reloads") times"
echo "ok: the site's address reaches Caddy and the app, reloading once"
