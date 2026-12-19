# How to: roll out a new automation in dry-run mode (#1197)
<!-- Index: Dry-run rollouts: end date, pass rule, auto reminder (#1197) -->

Source: user ask on #1175: the manager must not read dry-run logs.

## Procedure

1. Ship the automation in dry-run mode: it logs what it
   would do and changes nothing. Dry run is the default.
2. Write the end date and the pass rule in the PR body,
   as plain lines (same style as "Live check:"):

        Dry run until: 2026-12-20
        Pass rule: no ERROR line
        Pass rule: 5+ lines a day
        Dry run log: PATH

   One day is the usual length. `Pass rule:` is required
   with `Dry run until:`; `Dry run log:` is optional.
3. After the merge, deploy-main runs
   `tools/dry-run-reminder book` (step 7e). It stores
   card + date in `dry-run-reminders.json` in the state
   dir. A bad date or a missing rule puts a FAIL note on
   the card and books nothing.
4. A daily timer runs `tools/dry-run-reminder due`. On or
   after the date it files ONE Queued card "Dry run over:
   #CARD (from #PR)" with labels `worker-ok` and `deploy`.
   Its body holds the pass rules and the log path. Once
   per card + date.
5. The deployment agent checks the log against the pass
   rule, then opens a card that flips the automation live,
   or one that fixes it. The manager is not in the loop.

The grader warns when a diff adds a dry-run flag or mode
(DRY_RUN, --dry-run, "dry run by default") and the PR body
has no `Dry run until:` line.

## Timer

Units: `modules/system/dry-run-reminder.service` and
`.timer` (daily). Installing them is a manager step.
