# 0349: clock lanes warn at 90% and the long audit job runs detached
<!-- Index: Decision 0349: clock lanes warn at 90% || #4966, RCA 0234 -->
Topics: deploy-and-services testing

Status: accepted (#4966, RCA 0234)

## Context
The slow clock lane was at 100% of its 1500 s budget (RCA 0234). PRs adding a job met the wall one at a time.

## Options
1. Cut oversized timeouts to measured run times. Needs the live logs (not readable by workers); risky blind (audit-manager-day went 1800 -> 600 s, #2613, #2625).
2. Move jobs to the fast lane. Only 10 s "every" jobs fit there; audit-manager-day is an "at" job.
3. A second slow lane unit. New unit, deploy and sudo-free but more moving parts.
4. Make the one 600 s job a detached launcher (start-detached-job, as ux-walk-trigger, #4234) and warn at 90%.

## Choice
Option 4: smallest change, no live change to the audit's own cap (600 s RuntimeMaxSec), frees 19%. A 90% warning (a pain signal from a daily fast-lane job, plus a test that refuses a PR over 90%) gives the 10% head room the card asks for.

## Why
Common practice is a warning tier before the hard limit: GitHub Enterprise recommends warning at 70% and critical at 85% disk use (docs.github.com, recommended-alert-thresholds); Posit Connect uses 80% warning, 90% critical (docs.posit.co/connect/admin/opentelemetry/alerting.html). Reddit: asked via broker.
