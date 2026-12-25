# 0219 Shadow gate restarts at a mark after a merged fix (#3033)
<!-- Index: 0219 Shadow gate restart mark || accepted -->
Topics: workers testing

Status: accepted 2026-12-25. Part of #1728.

## Context
`gate()` in `modules/phase5/ledger.py` counted `unsafe` over all time, so one old `unsafe` row blocked a pair's gate forever, even after the fix merged. [Plan line 180](../plans/rebuild-phase-5.md) already says "the pair's fixes ship as normal PRs and the count restarts", but nothing marked the restart. [Decision 0206](0206-phase5-agreement-bars.md) keeps 0 `unsafe` as a hard bar, and [decision 0204](0204-phase5-open-questions.md) keeps the 20 item / 24 h floor.

## Options
- (a) A restart mark after a merged fix: `tools/shadow-report PAIR --restart PR --why TEXT` adds a mark; the gate counts only rows after the newest mark.
- (b) Keep all time: one `unsafe` ever means the pair never cuts over.
- (c) A 7-day window: old `unsafe` rows age out on their own.

## Choice
(a). The mark is a journal entry of type `shadow-restart` in the same task (`shadow-PAIR`) as the rows. It is refused unless gh says the PR is merged, and merged after the newest `unsafe` row of the pair (so a fix cannot predate the failure it claims to fix). Marks are only added. After the mark every count, the match bar and the floor start again; 0 `unsafe` stays a hard bar. The report shows the counts before the mark and lists every mark.

## Why
(b) contradicts plan line 180. (c) lets an unfixed failure pass just by waiting, which breaks 0206's hard bar. (a) ties the restart to a merged fix and to fresh evidence: the full floor must be met again after it.

Community practice (not official docs): canary tools restart the analysis on a new revision after a fix rather than forgiving old failures by time, e.g. [Flagger restarts analysis on new changes](https://oneuptime.com/blog/post/2026-03-13-how-to-debug-flagger-canary-that-gets-stuck-in-progressing-state/markdown) and [Argo Rollouts retries after a fix is pushed](https://octopus.com/blog/recover-automatically-from-failed-deployments); [NuoDB docs](https://nuodb.github.io/nuodb-cp-docs/docs/administration/troubleshoot/canaryrolloutfailed) describe the same restart step. No Stack Exchange answer was found. Reddit: asked via broker (PR body).

## Undo
Revert the PR. Marks stay in the journal; an old `gate()` ignores them (it reads only type `shadow`).
