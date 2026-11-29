#!/bin/sh
# With no admin, the first account that confirmed its address becomes one;
# with one, nothing changes. Runs against the Postgres that PGHOST, PGPORT
# and PGUSER name, in a database of its own. Run from the repository's root:
#
#   sh deploy/admins_test.sh
set -eu
export PGDATABASE=shirabe_admins_test
dropdb --if-exists "$PGDATABASE" 2>/dev/null || true
createdb "$PGDATABASE"
trap 'dropdb --if-exists "$PGDATABASE"' EXIT
psql -v ON_ERROR_STOP=1 -q <<'SQL'
create table users (id serial primary key, confirmed text not null default '');
create table admins (id serial, user_id integer not null references users);
insert into users (confirmed) values (''), ('2026'), ('2026');
SQL
SHIRABE_ADMINS_WAIT=2 sh deploy/admins.sh > /dev/null
SHIRABE_ADMINS_WAIT=2 sh deploy/admins.sh > /dev/null
got=$(psql -tAc "select string_agg(user_id::text, ',' order by id) from admins")
if [ "$got" != "2" ]; then
  echo "FAIL: the admins are $got"
  exit 1
fi
echo "ok: the first confirmed account is the admin, once"
