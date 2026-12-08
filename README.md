# shirabe

shirabe (調べ, "melody") is a music app built with [senro](https://github.com/kanso-lang/senro),
the web framework for [kanso](https://github.com/kanso-lang/kanso). It keeps
artists, their albums, and each album's tracks, with an audio file for each
track. It is also senro's first app outside senro's own repository, so what
it needs and senro lacks becomes senro's next change.

## Running it

The app needs kanso, senro's command on the PATH, and a Postgres it can
reach through the usual `PG*` variables:

```
kanso install .
senro test
senro server
```

`kanso install` fetches the senro release `hako.lock` pins. The app runs its
migrations as it starts.

## How it is deployed

A push to `main` runs CI, which builds kanso at the commit `.kanso-version`
pins, runs the tests, builds the release binary and the browser module,
and publishes them as a GitHub release. The browser module (`browser.kso`,
built into `public/senro/` with the runtime it runs on) draws each page a
browser opens from the bytes the server sends with the layout. The server asks for the latest release once a minute, checks
the download against its sha256, and restarts the app on it. Nothing logs in
to deploy.

The server is set up on its first boot by `deploy/cloud-init.yml`: Postgres,
Caddy in front of the app, and the timer that pulls releases. The database
password and the session secret are made there, at random, and never leave
the server.

The site's address is `deploy/domain`, shirabe.xyz. Before the app starts,
`deploy/site.sh` writes Caddy's configuration: the app at that address,
with `www.` and the server's `sslip.io` name redirecting to it. Caddy
fetches the certificates itself. The script gives the app the same
address, which its mail links and its passkeys are made for, so a passkey
made at another address does not work at this one. `deploy/site_test.sh`
checks it.

The app answers `/up` when it is running and can reach Postgres, as Rails 8's
health check does. On the server, `deploy/watch.sh` asks it every minute,
from a timer that `deploy/watch_install.sh` installs as the app starts. Two
misses in a row mean the app is hung or gone: the last 300 lines of its log
are kept in `/var/lib/shirabe-watch/hung-<time>.log`, and the app is
restarted. The watchdog also reads the log for errors, meaning a request
answered 500, an error the app raised or a crash. It mails the admins about
a restart or an error at most once every ten minutes, through the app's own
mail setting. From outside, the `up` workflow asks the site's `/up` every
ten minutes. A failed run means the site is down in a way the watchdog
cannot mend, such as the server itself, and GitHub mails the failure.
`deploy/watch_test.sh` runs the watchdog without a server.

The app sends its mail through Gmail. The address and an app password are
the repository's `GMAIL_ADDRESS` and `GMAIL_APP_PASSWORD` Actions secrets.
The server makes a key pair on its first start and serves the public half
at `/mail-key.pem`. CI encrypts the mail setting to that key and puts it in
the release, and `deploy/mail.sh` decrypts it on the server before the app
starts, so the password is readable only there. After changing a secret,
run the `ci` workflow on `main` by hand to publish a release that carries
it. `deploy/mail_test.sh` checks the whole trip.

Sign-up and the password-reset form ask Cloudflare Turnstile whether a
person sent them, once the repository has the widget's two keys as the
`TURNSTILE_SITE_KEY` and `TURNSTILE_SECRET_KEY` Actions secrets. They travel
to the server sealed with the mail setting. Without them the forms still
turn away a program that fills their hidden field, and each lets one
address in ten times an hour and everyone together a hundred times a day.

Hetzner has no spending cap. Its console's Usage page sends an email
warning when a project's month passes an amount, set on the shirabe
project at $25. A warning stops nothing: a server costs money until it
is deleted, even switched off.
