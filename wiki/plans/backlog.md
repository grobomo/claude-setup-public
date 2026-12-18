# Backlog: one-time worker jobs (#995, phase 2 of #976)
<!-- Index: Backlog of one-time worker jobs (#995) || `tools/file-standing-card` files the top unfiled entry (P4) when no standing job is due -->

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

## plans-to-phases-1
- title: Plans: add a Phases list to open plans (batch 1 of 4)
- source: wiki/plans/auto-refill-queue.md
Plan: The planner (refill-backlog-from-plans.py) reads only a
numbered list under "## Phases", so these open plans feed no work
and workers sit idle (2026-12-17 06:25 CST). For each plan below,
add a "## Phases" section: a numbered list of the steps still to
build, one worker card each, in build order. Mark a built step
"built: #N" (merged PR or closed card) so the planner skips it.
Steps that need gsu, a deploy tap or the user stay out of the list
(say so in a line under it). Do not change other content; update
each Status line only if it is wrong. Plans:
wiki/plans/279-sudo-audit-install-plan.md
wiki/plans/563-swipe-review.md wiki/plans/backup-and-recovery.md
wiki/plans/browser-live-view.md wiki/plans/claude2-real-work.md
wiki/plans/claude-unix-user.md wiki/plans/claude-usage.md
wiki/plans/claude-user-migration.md

## plans-to-phases-2
- title: Plans: add a Phases list to open plans (batch 2 of 4)
- source: wiki/plans/auto-refill-queue.md
Plan: The planner (refill-backlog-from-plans.py) reads only a
numbered list under "## Phases", so these open plans feed no work
and workers sit idle (2026-12-17 06:25 CST). For each plan below,
add a "## Phases" section: a numbered list of the steps still to
build, one worker card each, in build order. Mark a built step
"built: #N" (merged PR or closed card) so the planner skips it.
Steps that need gsu, a deploy tap or the user stay out of the list
(say so in a line under it). Do not change other content; update
each Status line only if it is wrong. Plans:
wiki/plans/disk-under-70.md wiki/plans/essence-transfer-tests.md
wiki/plans/fleet-deploy.md wiki/plans/gsu-run-rename.md
wiki/plans/https-private-ca.md
wiki/plans/issue-process-alignment.md
wiki/plans/leak-scan-all-projects.md wiki/plans/level-rename.md

## plans-to-phases-3
- title: Plans: add a Phases list to open plans (batch 3 of 4)
- source: wiki/plans/auto-refill-queue.md
Plan: The planner (refill-backlog-from-plans.py) reads only a
numbered list under "## Phases", so these open plans feed no work
and workers sit idle (2026-12-17 06:25 CST). For each plan below,
add a "## Phases" section: a numbered list of the steps still to
build, one worker card each, in build order. Mark a built step
"built: #N" (merged PR or closed card) so the planner skips it.
Steps that need gsu, a deploy tap or the user stay out of the list
(say so in a line under it). Do not change other content; update
each Status line only if it is wrong. Plans:
wiki/plans/log-forwarding.md wiki/plans/modules.md
wiki/plans/office-watchdog.md wiki/plans/online-browsing.md
wiki/plans/private-wiki-pages.md
wiki/plans/receptionist-chat-pictures.md
wiki/plans/receptionist-web-lookup.md
wiki/plans/secure-bulk-vpn-onboarding.md

## plans-to-phases-4
- title: Plans: add a Phases list to open plans (batch 4 of 4)
- source: wiki/plans/auto-refill-queue.md
Plan: The planner (refill-backlog-from-plans.py) reads only a
numbered list under "## Phases", so these open plans feed no work
and workers sit idle (2026-12-17 06:25 CST). For each plan below,
add a "## Phases" section: a numbered list of the steps still to
build, one worker card each, in build order. Mark a built step
"built: #N" (merged PR or closed card) so the planner skips it.
Steps that need gsu, a deploy tap or the user stay out of the list
(say so in a line under it). Do not change other content; update
each Status line only if it is wrong. Plans:
wiki/plans/social-secretary.md wiki/plans/subagent-model-rules.md
wiki/plans/todo-app-login.md wiki/plans/token-read-audit.md
wiki/plans/updates-feed.md wiki/plans/vps2-workers.md
wiki/plans/vps-builder.md wiki/plans/wiki-viewer.md
wiki/plans/workers-do-all-work.md

## plan-phases-lint
- title: Plans: check that open plans have a Phases list
- source: wiki/plans/auto-refill-queue.md
Plan: Add a check (in the existing wiki checks, with a test) that
fails when a plan whose Status starts "planned" or "building" has
no "## Phases" numbered list, so new plans stay visible to the
planner. Add the rule to wiki/plans/README.md. Run it after the
plans-to-phases batches merge; until then list misses as a warning.

## qa-note-auto
- title: QA watch: tools/write-qa-notes posts the 24 h notes itself
- source: wiki/plans/qa-watch.md
Plan: Every day about 26 Verify cards come due a 24 h status note
(board qa-due), and the manager writes nearly the same note by
hand (2026-12-17: 27 cards, about 6 min of gh calls). Build
tools/write-qa-notes (python, tests first) that, for each due card:
1. collects evidence: comments since the last note by anyone but
   the bot ("[L4 ...]" prefix = bot); newer cards whose body says
   "(from #N)" or "part of #N"; the card's module service active
   (when the card names one, else the comms-app service);
2. all clean: posts the standard note via board qa-note N -F FILE,
   saying exactly what was checked and the CST time;
3. anything found (a user reply, a follow-up card, a service down):
   posts NO note, adds one secretary alert listing those cards.
Run it from the secretary timer once an hour (one gh list call for
the follow-up search, not one per card). Tests: clean card ->
note; user reply -> alert, no note; follow-up card -> alert; bot
comments ignored; qa-note failure -> no mark. Add a lesson.
