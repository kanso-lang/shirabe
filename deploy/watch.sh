#!/bin/sh
# Run as root every minute by shirabe-watch.timer (deploy/watch_install.sh),
# with the app's settings from /etc/shirabe/env and its mail setting from
# /etc/shirabe/mail.env.
#
# It asks the app's /up. Two misses in a row, two minutes, mean the app is
# hung or gone, so the last of its log is kept in the state directory and
# the app is restarted. And it reads the log since it last looked for
# errors: a request answered 500, an error the app raised, or a crash. Both
# are mailed to the site's admins, at most once every ten minutes, through
# the mail server the app sends with; what waits is sent with the next.
#
# Each outside command can be replaced, so deploy/watch_test.sh can run it
# without a server: SHIRABE_UP_URL, SHIRABE_RESTART, SHIRABE_JOURNAL,
# SHIRABE_MAILER, SHIRABE_NOW and SHIRABE_WATCH_STATE.
set -u
state=${SHIRABE_WATCH_STATE:-/var/lib/shirabe-watch}
up=${SHIRABE_UP_URL:-http://127.0.0.1:${PORT:-3000}/up}
restart=${SHIRABE_RESTART:-systemctl restart shirabe}
journal=${SHIRABE_JOURNAL:-journalctl -u shirabe --no-pager -o short-iso}
now=${SHIRABE_NOW:-$(date +%s)}
quiet=600
mkdir -p "$state"

# The admins' addresses, and the mail itself through curl's SMTP, signed in
# as the address `SENRO_MAIL` names.
admins() {
  psql -tAc "select email from users join admins on admins.user_id = users.id"
}

send() {
  subject=$1
  if [ -n "${SHIRABE_MAILER:-}" ]; then
    sh -c "$SHIRABE_MAILER \"\$1\"" mailer "$subject"
    return
  fi
  way=${SENRO_MAIL:-}
  [ -n "$way" ] || { echo "shirabe watch: no SENRO_MAIL, nothing mailed"; cat >/dev/null; return; }
  rest=${way#*://}; who=${rest%%@*}; hostport=${rest#*@}
  user=$(printf %s "${who%%:*}" | sed 's/%40/@/g; s/%2B/+/g; s/%25/%/g')
  pass=${who#*:}
  msg=$(mktemp)
  {
    printf 'From: shirabe <%s>\r\n' "$user"
    printf 'To: %s\r\n' "$(admins | paste -sd, -)"
    printf 'Subject: %s\r\n' "$subject"
    printf 'Date: %s\r\n\r\n' "$(date -R)"
    cat
  } > "$msg"
  rcpts=""
  for to in $(admins); do rcpts="$rcpts --mail-rcpt $to"; done
  # shellcheck disable=SC2086
  curl -s --ssl-reqd --url "smtp://$hostport" --user "$user:$pass" \
    --mail-from "$user" $rcpts -T "$msg" ||
    echo "shirabe watch: the mail was not sent"
  rm -f "$msg"
}

# Whatever waits is mailed when ten minutes have passed since the last.
flush() {
  [ -s "$state/waiting" ] || return 0
  last=$(cat "$state/mailed" 2>/dev/null || echo 0)
  [ $((now - last)) -ge "$quiet" ] || return 0
  subject=$(head -1 "$state/waiting")
  tail -n +2 "$state/waiting" | send "$subject"
  echo "$now" > "$state/mailed"
  rm -f "$state/waiting"
}

# Adds a report to what waits; the first one waiting names the mail.
held() {
  [ -s "$state/waiting" ] || echo "$1" > "$state/waiting"
  cat >> "$state/waiting"
}

if curl -fsS -m 10 -o /dev/null "$up" 2>/dev/null; then
  rm -f "$state/misses"
else
  misses=$(( $(cat "$state/misses" 2>/dev/null || echo 0) + 1 ))
  echo "$misses" > "$state/misses"
  if [ "$misses" -ge 2 ]; then
    log="$state/hung-$now.log"
    sh -c "$journal -n 300" > "$log" 2>&1
    sh -c "$restart"
    rm -f "$state/misses"
    echo "shirabe watch: no answer from $up twice, restarted; log in $log"
    {
      echo "shirabe did not answer /up for two minutes, and was restarted."
      echo
      echo "The last 300 lines of its log before the restart, kept in $log:"
      echo
      cat "$log"
      echo
    } | held "shirabe was restarted"
  fi
fi

# journalctl --since takes in the whole second it is given, the second the
# last look began, and this script's own /up request is logged in that
# second. So the errors read last time are kept, and a line among them is
# not reported again.
seen=$(cat "$state/seen" 2>/dev/null || echo $((now - 60)))
found=$(sh -c "$journal --since @$seen" 2>/dev/null |
  grep -E ' 500 in [0-9]+ms|error\[|panicked|unhandled|could not' || true)
touch "$state/reported"
errors=$(printf '%s\n' "$found" | grep -vxF -f "$state/reported" | grep . || true)
printf '%s\n' "$found" > "$state/reported"
echo "$now" > "$state/seen"
if [ -n "$errors" ]; then
  {
    echo "shirabe logged these errors:"
    echo
    printf '%s\n\n' "$errors"
  } | held "shirabe logged errors"
fi
flush
exit 0
