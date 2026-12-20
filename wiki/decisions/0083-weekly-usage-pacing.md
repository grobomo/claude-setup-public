# 0083: pace the manager by the weekly usage limit: ok, lean, triage (#783)
<!-- Index: 0083: pace the manager by the weekly usage limit: ok, lean, triage (#783) || proposed -->

Status: accepted 2026-12-16 (manager, on merge of PR 564); was proposed 2026-12-16 (claude2, card #783; manager accepts on merge). Built from the card's plan, agreed with the user. The thresholds come from the manager's decision on card #783 (comms repo), given in the PR #564 review.

## Context
On 2026-12-15 the manager hit the weekly usage limit about 3 h before the weekly reset (RCA from #781). For 3 h no secretary items were handled, no PRs were reviewed, and a worker sat on a stuck PR. The usage alert at 90% (modules/claude/usage/report-claude-usage.py) told the user, but nothing changed the manager's behaviour: the Stop hook kept pushing "keep working through the board" and the daily reflection still ran two model stages.

Data already on the server: the status line appends `epoch,five_hour_pct,seven_day_pct,seven_day_resets_at` to `usage-limits.csv` (modules/claude/usage/show-claude-statusline.py). A manual pause file (`usage-pause-until`, #72, #76) exists but needs a person or Claude to write it.

## Options
1. Keep the alert only. Did not work on 2026-12-15.
2. A fixed cap only: at >= 95% weekly, triage. Simple, but it acts only at the very end; a week that burns fast on Monday runs out mid-week with no warning step.
3. Cap plus pace: compare the share of the limit used with the share of the week gone, and add a middle step before the cap.

## Choice
Option 3, read by one tool, `tools/usage-pace`, used by three places.
- Modes:
  - triage: weekly >= 95%.
  - lean: (weekly >= 80% and pace > 5) or weekly >= 90%, where pace = weekly% - elapsed% (points ahead of the week). When the reset time is unknown (no pace): weekly >= 90%.
  - ok: otherwise.
- Fail open: missing file, no usable row, or newest row older than 2 h -> ok (with "missing" / "stale"). A broken data path must never slow the manager down; the alert still covers the user.
- Effects:
  - Start hook (show-session-facts.sh): one line "Usage pace: MODE (weekly N%, week M% gone)" and the mode's rule in one sentence.
  - Stop hook (keep-working-on-stop.py), triage: still blocks for secretary items, new worker FLAGs and worker PRs to review (merges); then allows the stop. No board lint, self-review, Queued cards or "keep working" push. Lean: unchanged (the start-hook rule guides it).
  - Lean, what the manager drops: no subagents, no research, no reflection model run. Reviews stay (merges and worker PRs are never paced out).
  - Daily reflection: lean or triage -> skip the whole run, print why. The post step treats a missing day folder as "nothing to post" (exit 0), which also fixes the STOP-ALL day.
- Thresholds are env vars (`PACE_TRIAGE` 95, `PACE_LEAN_MIN` 80, `PACE_LEAN_AHEAD` 5, `PACE_LEAN_MAX` 90, `PACE_STALE_MIN` 120) so they can be tuned without a code change.

## Why
- Triage keeps exactly the work only the manager can do (user items, merges, flags) alive until the reset, instead of spending the last 5% on a deep review and then going dark for hours.
- Lean needs both a high total (>= 80%) and spending ahead of the week (pace > 5), so a heavy Monday alone does not slow the manager; from 90% it is lean regardless, leaving a margin before the 95% triage.
- One tool, one output line: the hooks stay small and the rule is tested in one place.

## Not done (later cards)
- Moving heavy work to workers on other accounts: the lean rule says so in words; automatic routing by mode is a separate change to the router.
- The 5-hour window is not used; the incident was the weekly cap.

## Research (rule 7)
- Community: Reddit not reachable from the worker; asked via the broker on the PR. Web search found blogs only (weak evidence): the weekly cap is shared by all Claude apps and resets at a fixed account time; "strategic pacing" is advised without detail (dev.to posts on Claude Code weekly limits, read 2026-12-16).
- Existing projects: no pacing tool found; usage trackers exist, but this repo already records the numbers.

## Test
tests/test_usage_pace.sh (each mode, stale, empty field, missing file), test_work_hooks.sh 25a-25j, test_run_daily_reflection.sh and test_post_daily_reflection.sh (#783 checks).
