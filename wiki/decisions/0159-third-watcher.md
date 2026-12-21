# 0159: Third watcher is a hosted dead-man check (Healthchecks), rule 6 review (#1812)
<!-- Index: 0159 Third watcher: hosted check, rule 6 review (#1812) -->
Topics: deploy-and-services security

Status: accepted as a review, 2026-12-21. The account and URL are a manager step (not done).

## Context
If both hosts are down, nobody alerts. Plan wiki/plans/rebuild-phase-7.md section 4 recommends option A, a hosted check (healthchecks.io), over a scheduled GitHub workflow (B). Part of #1728.

## Options
A hosted check; B scheduled workflow (delayed under load, off after 60 days idle, silent if GitHub is down); D self-hosted on a third machine (none exists); C both. Community opinion (Reddit and Stack Exchange) was not checked here: no access. Plan section 4 holds the notes.

## Choice
A. Heartbeat from the VPS tick, plus one ping from the main host. Script: modules/deadman/third-watcher-ping.

## Why: rule 6 review
Facts read on 2026-12-21 from the vendor pages (healthchecks.io/docs/http_api, /about, github.com/healthchecks/healthchecks).
- Source: hosted service of SIA Monkey See Monkey Do, a one-person company (Latvia). Software is open source, BSD-3-Clause, about 10.6k stars on GitHub. Not read: first commit date, release dates (page did not show them).
- Code: nothing installed. A ping is one HTTPS GET to hc-ping.com/UUID (or /PING_KEY/SLUG); GET, HEAD and POST work; /fail reports failure at once. Limit: at most 5 pings a minute per check. Our script sends GET only, no body.
- Permissions: we hold the ping URL (secret: anyone with it fakes a heartbeat; stored 0600 in a file outside the repo), an account (email) and an alert address. No API key, no sudo.
- Dependencies: none. curl is already on the hosts.
- Integrity: nothing downloaded. Pinned by recording the URL format and review date (above).
- Track record: the about page says database failover is manual and multi-hour outages are possible. Advisories and status history not checked: open item.
- Privacy: the sender IP reaches the vendor. The privacy page was not read, so what a ping stores is unverified. We send no body and name checks `main-host` and `vps`, never hostnames.
- Failure of the watcher itself: grace about 70 min (2 x the 35-min rule), two alert channels. The ping never fails the tick: off if the URL file is missing, exit 0 on any failure.

## Needs the manager
Create the account, two checks (names `vps`, `main-host`), grace 70 min, two alert channels; write each URL to ~/.config/deadman/third-watcher-url (mode 0600) on its host; read /privacy/ and the status page first.
