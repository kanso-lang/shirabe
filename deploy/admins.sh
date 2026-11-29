#!/bin/sh
# Run as root once the app has started, by `ExecStartPost=+` in
# shirabe.service, with the app's database settings from /etc/shirabe/env.
# While there is no admin, the first account that confirmed its address is
# made one: the account that made the site. The app makes the `admins` table
# as it starts, so this waits for it. Once there is an admin this changes
# nothing.
set -eu
asked() {
  psql -tAc "select 1 from information_schema.tables
    where table_name = 'admins'"
}
tries=0
until [ "$(asked)" = 1 ]; do
  tries=$((tries + 1))
  if [ "$tries" -ge "${SHIRABE_ADMINS_WAIT:-60}" ]; then
    echo "shirabe admins: the admins table is not there yet"
    exit 0
  fi
  sleep 1
done
psql -v ON_ERROR_STOP=1 -q <<'SQL'
insert into admins (user_id)
select id from users where confirmed <> ''
  and not exists (select 1 from admins)
order by id limit 1;
SQL
echo "shirabe admins: $(psql -tAc 'select count(*) from admins') admin(s)"
