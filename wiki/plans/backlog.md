# Backlog: one-time worker jobs (#995, phase 2 of #976)

When no standing job in [standing-work.md](standing-work.md) is due,
`tools/file-standing-card` files the top entry here that has no
`- filed: #N` line and is not in the state file, as a Queued worker-ok
card at P4 (user cards at P3 go first), and records it in the state file
as `backlog:<id>` (#1003; this file is never written by the tool). A
hand-written `- filed: #N` line means skip this entry. Format as standing-work.md, but
with no `cadence:`. Each entry names its source plan. Add jobs at the
bottom; never put secrets or hostnames in them. The planner role agent (#999) adds
entries from plan phases to its own file in the state dir, not here.

## drift-alert
- title: Health checks: unit-file drift alert
- source: wiki/plans/health-checks.md
Plan: Build the "unit-file drift alert" the health-checks plan lists as
left: a check that warns when an installed systemd unit differs from
its copy in the repo. Follow the plan's manifest-runner format, add a
test with a fixture that drifts and one that does not, and update the
plan's Status line.

## scan-all-repos
- title: Leak scan: build tools/scan-all-repos
- source: wiki/plans/leak-scan-all-projects.md
Plan: The leak-scan plan says tools/scan-all-repos (daily local run)
is not found. Build the smallest version that runs the existing scan
on each repo the plan names, with an offline test, or show in the PR
why it is not needed and update the plan's Status line.

## reflection-cost
- title: Daily reflection: step 5 cost check and tuning
- source: wiki/plans/daily-reflection.md
Plan: Do step 5 of the daily-reflection plan (it was due 2026-12-15):
measure what the reflection run costs from the logs, compare with the
plan's budget, and tune the prompt or schedule if over. Put the
numbers in the PR and update the plan's Status line.

## install-prereqs-script
- title: Install prereqs: first cut of scripts/install-prereqs.sh
- source: wiki/plans/install-prereqs.md
Plan: The install-prereqs plan wants one script, not built. Collect
the existing pieces (modules/system/packages) into a first
scripts/install-prereqs.sh that has a dry-run mode and a test that
needs no root. Do not run it for real. Update the plan's Status line.

## essence-report
- title: Essence transfer tests: step 5 report and lessons
- source: wiki/plans/essence-transfer-tests.md
Plan: Step 5 of the essence-transfer plan is the report. Collect the
BARE and ESSENCE run results that exist, write the report page in
wiki/, add a lesson for each reusable finding, and list which runs
are still missing. Update the plan's Status line.
