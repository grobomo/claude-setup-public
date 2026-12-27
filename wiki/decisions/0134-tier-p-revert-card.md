# 0134: Tier P merge followed by an alarm gets a revert card
<!-- Index: 0134 Tier P revert card || a tier P merge followed by an alarm files a revert card (#1560) -->

Topics: workers
Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/self-merge-pr:117); was proposed (2026-12-19, card #1560, follow-up of #1552 and decision 0133)

## Context

Tier P PRs (process tools) now merge on green CI and a blocking review, without the manager's hand (0133). If one breaks the office, nobody connects the alarm to the merge.

## Options

1. Do nothing: the L2 triage guesses a cause from logs.
2. Revert card: log each tier P merge; an alarm whose first-seen time is 0-1 h after one files a Queued worker-ok P1 card that names the merge SHA and the alarm key.
3. Auto-revert without a card: a worker-less revert is a merge by a script; no.

## Choice

Option 2. tools/self-merge-pr appends {t, pr, sha} to STATE_DIR/tier-p-merges.jsonl after a tier P merge (best effort, never fails the merge). run-alarm-agent.py reads it per inbox line and files at most one card per merge. The card says to check the cause first and revert only if the merge caused it. The alarm is still triaged as before.

## Should tier P paths also make an L4 item?

No. The alarm agent's protected() list stays CODEOWNERS only (tier S). Tier P was made mergeable on purpose; sending every L2 plan that names tools/route-* to the manager would undo 0133, and alarms about the router and watchdog are the ones workers fix most. The revert card is the safety net for tier P. Test: an L2 plan naming tools/route-prs still files a card.

## Consequence

A test that expected office-watchdog (now tier P) to go to L4 was already failing on main; it now uses a tier S path.
