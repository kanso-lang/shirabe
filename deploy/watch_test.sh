#!/bin/sh
# deploy/watch.sh with its outside commands replaced: /up is a file that is
# there or not, the log is a file, a restart and a mail are written down.
# The app answering restarts nothing. One miss restarts nothing; a second
# restarts the app once and mails its log. Errors in the log are mailed,
# and errors within ten minutes of a mail wait for the next, and a line
# read twice is mailed once. And
# deploy/watch_install.sh writes the timer's units once, and the first time
# leaves the log from before it to be mailed. Run from the
# repository's root:
#
#   sh deploy/watch_test.sh
set -eu
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
export SHIRABE_WATCH_STATE="$dir/state"
export SHIRABE_UP_URL="file://$dir/up"
export SHIRABE_RESTART="echo restarted >> $dir/restarts"
export SHIRABE_JOURNAL="cat $dir/log; true"
export SHIRABE_MAILER="sh -c 'echo \"subject: \$1\" >> $dir/mail; cat >> $dir/mail' mail"
touch "$dir/log"
fail=0
check() {
  if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1: wanted [$3], got [$2]"; fail=1; fi
}
count() { if [ -f "$1" ]; then grep -c "$2" "$1" || true; else echo 0; fi; }
run() { SHIRABE_NOW=$1 sh deploy/watch.sh > /dev/null; }

touch "$dir/up"
run 1000
check "the app answering is left alone" "$(count "$dir/restarts" restarted)" 0
rm "$dir/up"
echo "GET /albums/1 200 in 1ms" > "$dir/log"
run 1060
check "one miss restarts nothing" "$(count "$dir/restarts" restarted)" 0
run 1120
check "a second miss restarts the app once" "$(count "$dir/restarts" restarted)" 1
check "and mails it" "$(count "$dir/mail" 'subject: shirabe was restarted')" 1
check "with its log" "$(count "$dir/mail" 'GET /albums/1 200 in 1ms')" 1
touch "$dir/up"
run 1180
run 1240
check "answering again restarts nothing more" "$(count "$dir/restarts" restarted)" 1

echo "POST /albums 500 in 3ms" > "$dir/log"
run 1300
check "an error within ten minutes of a mail waits" "$(count "$dir/mail" 'subject: shirabe logged errors')" 0
: > "$dir/log"
run 1800
check "and is mailed once ten minutes have passed" "$(count "$dir/mail" 'subject: shirabe logged errors')" 1
check "naming the request" "$(count "$dir/mail" 'POST /albums 500 in 3ms')" 1
echo "GET /up 200 in 0ms" > "$dir/log"
run 2500
check "a log without errors mails nothing" "$(count "$dir/mail" 'subject:')" 2

# journalctl --since takes in the whole second it is given, which is the
# second the last look began. The watchdog's own /up request is logged in
# that second, so a line it wrote is read again a minute later.
echo "GET /up 500 in 1ms" > "$dir/log"
run 3200
run 3260
run 3900
check "a line read twice is mailed once" "$(count "$dir/mail" 'GET /up 500 in 1ms')" 1

mkdir "$dir/units"
echo "GET /albums/1 200 in 1ms, the last line before the hang" > "$dir/log"
export SHIRABE_WATCH_STATE="$dir/fresh"
first=$(SHIRABE_UNITS="$dir/units" sh deploy/watch_install.sh)
again=$(SHIRABE_UNITS="$dir/units" sh deploy/watch_install.sh)
SHIRABE_NOW=5000 sh deploy/watch.sh > /dev/null
check "the first install mails the log from before it" "$(count "$dir/mail" 'subject: shirabe.s watchdog is installed') $(count "$dir/mail" 'the last line before the hang')" "1 1"
SHIRABE_NOW=6000 sh deploy/watch.sh > /dev/null
check "and only once" "$(count "$dir/mail" 'subject: shirabe.s watchdog is installed')" 1
check "the installer writes the timer" "$(ls "$dir/units" | tr '\n' ' ')" "shirabe-watch.service shirabe-watch.timer "
check "and changes nothing the second time" "$(echo "$first" | grep -c changed) $(echo "$again" | grep -c changed || true)" "1 0"
exit $fail
