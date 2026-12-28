# AGENTS.md: shirabe

shirabe is a music app at https://shirabe.xyz, written in kanso with the senro
web framework. `README.md` says how to run it and how it is deployed.

How the work is run (the tracker, merging, the writing voice, a failing spec
before every fix) is written once, in kanso's `AGENTS.md` and `.agents/rules/`.
Those rules hold here too: clone https://github.com/kanso-lang/kanso and read
them. What is unfinished across the repositories is in kanso's
`design/handoff.md`, while that file exists. senro's rules are in
its own `AGENTS.md`.

## A merge deploys

A push to `main` runs CI, which publishes a release, and the server installs it
within about a minute. Merge a pull request when CI is green, with no go-ahead
needed. Clay: "you do not need my go-ahead to deploy you just deploy." Then watch
the run on `main` finish, and load https://shirabe.xyz/up and the home page.

## Building and testing

`.kanso-version` names the kanso commit this repository builds with. Build that
compiler in a checkout of its own:

```
git clone https://github.com/kanso-lang/kanso ~/kanso-pinned
(cd ~/kanso-pinned && git checkout "$(cat "$OLDPWD/.kanso-version")" && cargo build --release)
```

Then, with a Postgres running as `README.md` says:

```
kanso=~/kanso-pinned/target/release/kanso
$kanso install .
senro=$(awk '$1 == "kanso-lang/senro" { print $3 }' hako.lock)
KANSO=$kanso sh ~/.hako/kanso-lang/senro@$senro/bin/senro test
```

## Rules

- **No SQL in the app.** It reads and writes through its models. What they cannot
  express is a gap in senro, fixed there.
- **senro moves with `kanso install`**, which writes `hako.lock`.
- **No secret goes in a file, a log or a chat.** The mail and Turnstile keys are
  GitHub Actions secrets. The database password and session secret are made on
  the server and stay there.
- **Never sign in to the server to change something.** What it runs is what `main`
  published.
