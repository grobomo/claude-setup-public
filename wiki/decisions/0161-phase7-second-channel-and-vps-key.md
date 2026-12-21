# 0161: Phase 7 choices: ntfy.sh as the second alert channel, one forced-command key per job (#1798)
<!-- Index: 0161 Phase 7: ntfy second channel, per-job VPS keys, rule 6 review (#1798) || accepted -->
Topics: deploy-and-services security

Status: accepted, 2026-12-21. Decides the open choices of wiki/plans/rebuild-phase-7.md. The topic secret and the VPS keys are manager steps (not done).

## Context
Plan wiki/plans/rebuild-phase-7.md left four choices to the manager by 2026-12-21 18:00 CST (card #1798, part of #1728): the deadman's second alert channel, where the VPS gets its key, encryption at rest on the VPS, and whether the real restore drill may run before Phase 5 ends. The third watcher is already decided (0159, option A).

## Options
Second channel:
- ntfy, hosted (ntfy.sh): one HTTPS POST with curl, no account needed to send. Phase 2 plan recommends it (wiki/plans/rebuild-phase-2.md, Web Push excluded by 0150).
- ntfy, self-hosted on the VPS: no third party, but a new public service to run and patch.
- Email through an SMTP relay: needs a relay account, can land in spam, and the third watcher (0159) already alerts by email.
- Telegram bot: an extra account and a bot token (a secret).

VPS key (plan table):
- a: a key file on the VPS disk, mode 0600.
- b: the main host holds the key and passes it per call.
- c: a separate key per job.

## Choice
- Second channel: hosted ntfy.sh. The topic name is a long random string, kept in a file outside the repo, mode 0600, on each sending host. Alert text holds no hostnames, IPs or personal details (same rule as 0159).
- VPS key: a + c. Each job gets its own ssh key with a forced command (`receive-backup`, `deadman-record`, `takeback`); keys and restore-time secrets live on the VPS disk, mode 0600, under the dedicated VPS user.
- Encryption at rest on the VPS: none for now. Revisit in Phase 8.
- Real drill: may run before Phase 5's first cut-over (the hub is shadow-only, so stopping it stops nothing the user relies on). After that, only in a quiet hour the manager names on #1728.

## Why
- b cannot work: the restore runs while the main host is down, so the main host cannot hand the VPS a key then.
- c on top of a limits damage: a stolen backup key can only drop a backup file, not open a shell or start a restore.
- Self-hosted ntfy rejected for now: Debian stable (trixie) ships 2.11.0-2, below 2.22.0, the fix for a critical advisory (below); whether Debian backported the fix was not checked. It also adds a public service to patch. Hosted means nothing installed.
- No encryption at rest: secrets stay out of the copies (plan section 1), and the copy is mode 0600 under a dedicated user. A key stored on the same disk would add little. My reading, not measured.

## Rule 6 review: ntfy.sh
Facts read on 2026-12-21 from docs.ntfy.sh and the GitHub API.
- Source: github.com/binwiederhier/ntfy, Apache-2.0, created 2021-10-23, about 36k stars, pushed 2026-12-21, latest release v2.38.4 (2026-12-08). Hosted service ntfy.sh is run by the author.
- Code: nothing installed. Sending is one HTTPS POST with curl, which the hosts already have. The phone app is a user step.
- Permissions: the topic name works like a password ("the topic is essentially a password", publish docs). Access tokens exist if needed later. No account on the sending side, no sudo.
- Dependencies: none on our side.
- Integrity: nothing downloaded. Pinned by recording the POST format and this review date.
- Track record: one critical advisory, GHSA-pqhx-w72w-m393 / CVE-2026-39087, versions below 2.22.0, fixed in 2.22.0. It matters only to self-hosting; the hosted service runs the project's current code (my reading, not verified). No repository advisories beyond that.
- Privacy (docs.ntfy.sh/privacy): messages are cached (default 12 hours); logs are kept up to 60 days and backups up to 14 days; server logs do not contain the message body. The sender IP reaches the vendor.

Community opinion (Reddit, not official docs, thin): one thread argues about an AI-assisted ntfy refactor and suggests pinning versions; Gotify was named as an alternative. Stack Exchange could not be checked (search tool blocked). Links below.

## Needs the manager
1. Make a random topic name; write it to ~/.config/deadman/ntfy-topic (mode 0600) on each host.
2. User: install the ntfy app on the phone and subscribe to the topic (phone-OK step).
3. Make three ssh keys on the VPS user, each with its forced command in authorized_keys.
4. Plan step 6 live alert test proves the channel end to end.

## Sources
- https://docs.ntfy.sh/publish/
- https://docs.ntfy.sh/privacy/
- https://github.com/binwiederhier/ntfy
- https://github.com/advisories/GHSA-pqhx-w72w-m393
- https://reddit.com/r/selfhosted/comments/1rx2h7n/ntfy_alternatives/
- https://reddit.com/r/selfhosted/comments/1x015s1/self_hosted_ntfy_notifications_through_tailscale/
- https://reddit.com/r/selfhosted/comments/1qvq7l0/how_do_you_guys_monitor_your_services/
