# 0168: Second alert channel is email through the Healthchecks account, not ntfy (#2018)
<!-- Index: 0168 Second alert channel: email via Healthchecks, no phone app (#2018) || accepted, supersedes the second-channel item of 0161 -->
Topics: deploy-and-services security

Status: accepted 2026-12-21 (manager decision, part of #1728). Supersedes only the "Second channel" item of 0161. The key item of 0161 and its other choices stay.

## Context
0161 picked hosted ntfy.sh as the deadman's second alert channel; the user would install the ntfy app. On #1970 the user answered "No ntfy app". The channel must reach the phone without a new app, while the main host is down.

The first channel (`github:` in modules/deadman/channels.py) opens an issue with a token. The token in the plan is the user's own (#1970 item 3), so the issue is the user's own activity. GitHub's notification docs list own updates only as an email opt-in, and list four GitHub Mobile push types: direct mentions, assignments, review requests, deployment approvals. My reading: the GitHub channel records the alert on the board but does not push. Not tested.

## Options
- A. Email through Healthchecks. The account from 0159 (third watcher) gets alert checks; the deadman sends `/fail` to raise one and a success ping to clear it. Healthchecks emails on each change. Nothing new to vet, no new app, no mail server.
- B. A transactional email service. A new vendor, account, API key and rule 6 review, for the same result as A.
- C. Mail from the VPS itself. Not checked here whether the VPS provider allows outbound port 25; mail from a VPS address often lands in spam.
- D. GitHub push from another identity (a workflow as github-actions[bot], or a second account, that @mentions the user). Whether a bot mention pushes is unverified; a GitHub outage drops it, and it still needs a token to trigger.
- E. Email-to-SMS gateways. AT&T ended its gateway on 2025-06-17; Verizon says it ends by 2027-03-31.

## Choice
A. Channel list: `file:DIR`, `github:TOKEN_FILE:OWNER/REPO` (the record), `hc:URL_FILE` (the push, by email).

Rules for the `hc:` backend (worker card, part of #1728):
- Each alert raises its own email, and its "recovered" clears only that alert: one check per alert key (a slug from the key), not one shared check.
- An alert check must never alert because nobody pinged it (Healthchecks alerts on a late check). The card picks and tests the way: for example a period and grace longer than any open alert, or a success ping on each quiet tick.
- The URL file holds the project ping URL, mode 0600, outside the repo; never printed. The ping body holds the alert text, cut to fit the 100 kB limit, with no hostnames, IPs or personal details (same rule as 0159).
- Retry like the other backends; a failed send never fails the tick.

## Why
- No new app, no new vendor: Healthchecks was vetted in 0159 and is needed anyway as the third watcher.
- One vendor now carries both the third watcher and the push. If Healthchecks is down, the GitHub issue still records the alert, but nothing pushes. Accepted for now; revisit after a Healthchecks outage, or if option D passes a live test.
- Email reaches the phone only if the user reads that address on the phone. The live alert test (how-to step 8) proves it end to end.

## Account and personal data
The Healthchecks account and its alert address are the user's email: personal data sent to an outside service. 0159 listed "create the account" as a manager step; it is a user step (sign-up on the phone browser), asked on #1970.

## Not checked
- The http_api page does not say outright that `/fail` alerts at once ("Actively signaling a failure minimizes the delay"), whether the email shows the ping body, or that a success ping after `/fail` sends an "up" email. The backend card checks these against a real check before the live test.
- Community opinion: Reddit (quarantined tool, r/selfhosted) gave 5 off-topic hits; Stack Exchange showed no relevant threads. Vendor and blog posts on the dead-man pattern say to send critical alerts to more than one channel (weak evidence).

## Sources
- https://docs.github.com/en/subscriptions-and-notifications/get-started/configuring-notifications
- https://healthchecks.io/docs/http_api/
- https://healthchecks.io/docs/attaching_logs/
- https://www.att.com/StopEmail2Text
- https://www.verizon.com/support/vtext-vzwpix-shutdown/
- https://dev.to/krissv/monitoring-github-actions-scheduled-workflows-a-practical-guide-31h7
