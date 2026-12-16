# Lesson: a tool that reads config must have that config for every account that runs it (#713)

read-card and doing read REPO from the account's own board.env. setup-worker-account wrote none, so workers could not re-read their card (#708). Fix: setup writes a minimal board.env (REPO= and PUBLIC_REPO= names only, mode 600, no token), chosen over passing REPO in the router env because it adds no new secret path and works for any shell, not only router-started runs. When a tool gains a config need, grep who sets up the accounts that run it.

Check: `tools/setup-worker-account --check USER` prints "OK   board repo".
