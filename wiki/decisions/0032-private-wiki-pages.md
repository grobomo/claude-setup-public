# 0032: Server state and open gaps go in a private wiki
<!-- Index: 0032: Server state and open gaps go in a private wiki -->

Status: accepted 2026-12-08 (user, #69: "make the gaps private and
I'll access the private wiki over wireguard or ssh tunnel. There
are no IPs leaked now but one day there might be").

## Context
The public wiki held this server's change log and its CIS scan
triage (which checks still fail here). Useful to an attacker; not
needed by someone copying the setup.

## Options
a. Keep all public, scrub carefully (today's state).
b. Private repo pages, pushed by the config snapshot. (chosen)
c. A second private repo just for the wiki: more to manage.

## Choice
Public = finished, general setups anyone can copy. Private =
THIS server's state and open gaps:
- ~/claude-setup-private/wiki/server-changelog.md
- ~/claude-setup-private/wiki/plans/cis-scan-triage.md
- any later page listing open gaps of this server.
Pushed to the private repo's wiki/ by save-personal-configs.py
(SNAPSHOT_WIKI_ROOT). Scan there blocks secrets only; IPs and
names are allowed. The web app's wiki shows public + private.

## Not done
Old versions stay in the public git history (rewrite asked on
#69; my pick: keep, the scan found no IPs, secrets or names).

Plan: ../plans/private-wiki-pages.md
