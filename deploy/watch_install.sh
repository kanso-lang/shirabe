#!/bin/sh
# Run as root once the app has started, by `ExecStartPost=+` in
# shirabe.service. Installs the timer that runs deploy/watch.sh every
# minute, and starts it. A unit already there and unchanged is left as it
# is. It never fails, since a failure here would mark the app's own start
# failed.
units=${SHIRABE_UNITS:-/etc/systemd/system}
here=$(cd "$(dirname "$0")/.." && pwd)
service="[Unit]
Description=watch shirabe: restart it when /up does not answer, and mail its errors
[Service]
Type=oneshot
EnvironmentFile=/etc/shirabe/env
EnvironmentFile=-/etc/shirabe/mail.env
ExecStart=/bin/sh /srv/shirabe/current/deploy/watch.sh"
timer="[Unit]
Description=watch shirabe every minute
[Timer]
OnBootSec=2min
OnUnitActiveSec=1min
[Install]
WantedBy=timers.target"
changed=""
for pair in "shirabe-watch.service:service" "shirabe-watch.timer:timer"; do
  file=$units/${pair%%:*}
  eval "want=\$${pair#*:}"
  if [ "$(cat "$file" 2>/dev/null)" != "$want" ]; then
    printf '%s\n' "$want" > "$file" && changed=yes
  fi
done
if [ -z "${SHIRABE_UNITS:-}" ]; then
  [ -z "$changed" ] || systemctl daemon-reload || true
  systemctl enable --now shirabe-watch.timer >/dev/null 2>&1 || true
fi
echo "shirabe watch: the timer is installed${changed:+ (changed)} from $here"
exit 0
