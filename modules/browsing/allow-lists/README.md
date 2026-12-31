# Browser allow lists, one file per role (#4437)
<!-- Index: Browser allow lists per role || worker.txt holds only the app origin -->

Each `ROLE.txt` lists the origins a role's browser may open. Format: one origin per line (`scheme://host:port`); blank lines and lines starting with `#` are ignored. No paths, no wildcards, no secrets.

Enforcement is outside the browser: a filtering proxy per worker plus an nftables rule that lets the worker's uid reach only that proxy (see [decision 0312](../../../wiki/decisions/0312-browser-url-allow-list-per-role.md) and [the gsu steps](../gsu-browser-egress-steps.md)). The proxy is generated from these files; the browser's own settings are never the barrier.

## Roles
- `worker.txt`: the worker role. This app only (`http://127.0.0.1:8080`). Other roles get their own file when they need a browser.

## Changing a list
A new origin is a decision: open a card, say which role and why. Adding a line here changes nothing live until the manager reloads the proxy (gsu step).
