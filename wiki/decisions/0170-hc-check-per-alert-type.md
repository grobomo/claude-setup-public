# 0170: One Healthchecks check per alert type, not per outage (#2046)
<!-- Index: 0170 hc: one check per alert type (deadman-ping, deadman-backup) (#2046) || accepted by the manager on board card 2031 -->
Topics: deploy-and-services

Status: accepted (manager decision on board card 2031, option a; part of #1728). Refines 0168: only how the `hc:` channel names its checks.

## Context
`hc:` (0168) made the slug from the alert key, and deadman-check keys each outage by its start time. So every outage auto-created a new check (1 day period) that tick pinged forever; over months this can pass the account's check limit.

## Options
- a. Stable type slugs: `deadman-ping` and `deadman-backup`. deadman-check passes the type as `topic`; keys stay as they are, so the file, ntfy and github backends behave as before.
- b. Keep per-outage slugs and prune old ones through the Healthchecks management API. Needs the management API key (a new secret on the server) and more code.

## Choice
a.

## Why
It stops the growth at the source, with no new secret. A closed check gets a success ping at most once an hour (time kept in hc-slugs.json), so the run interval never matters for rate limits; an open alert of one type does not stop the other type's ping. Nothing is installed yet (Phase 2 waits on #1970), so old per-outage slugs need no migration.
