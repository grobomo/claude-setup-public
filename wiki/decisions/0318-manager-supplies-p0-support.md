# 0318: the manager supplies P0 support; it does not build the P0 (#4497)
<!-- Index: 0318 The manager supplies P0 support, a watch list with an enforcer (#4497) -->

Topics: workers

Status: accepted (card #4497, dl-73eea85d, part of #1728). Supersedes none; builds on 0123 (delegate, do not do), 0124 (one writer per assignment) and 0069 (approvals wait silently).

## Context
P0 work is done by workers and the planner. The manager's job (0123) is to supply what they need. Nothing showed when that supply was missing: a fleet idle on p0-standby looked like "nothing to do".

## Choice
The manager watches these P0 signals and, when one is over its threshold, delegates the missing supply (workers, a faster planner, a quicker approval path, an unblocked PR) with `tools/delegate "p0-support:SIGNAL ..."`.

| Signal | Threshold | Manager action | Checked by |
|---|---|---|---|
| fleet-busy | avg under 60% and top idle cause p0-standby or none-startable | delegate cards or workers for P0 | p0-support.py |
| planner-gap | no planner tick for 30 min | delegate a planner fix | p0-support.py |
| approval-age | Pending approval card untouched 12 h | delegate a quicker path | p0-support.py |
| P0 card supply low | stays in #4441 (dl-a3996ce7) | n/a here | not here |
| stuck P0 PRs | alarms in #4443 | n/a here | not here |

Needs only the user can give (spending, a new VPS, access) go as one silent Pending approval card, never a chat ask (0069).

## Enforcer
`modules/claude/continuous-work/p0-support.py` reads local files only. A signal is covered when `delegate.jsonl` has an open row (not done, no card title names its key yet) whose text contains `p0-support:SIGNAL`. Output:
- SESSION FACTS (`show-session-facts.sh`): `P0 support: KEY for SIGNAL`, or `P0 support: none for SIGNAL` plus a Rule break line.
- Stop hook (`keep-working-on-stop.py`): blocks with P0 SUPPORT MISSING while a signal has no key, and logs `rule:p0-support` (once per signal per hour) into manager-rules.log, which the office watchdog counts as a manager rule break.
- Status line (`modules/claude/usage/show-claude-statusline.py`): ` | P0 KEY` or ` | P0 none`; nothing when calm.

Test: `modules/claude/continuous-work/tests/test_p0_support.sh` (fails with the enforcer off).

## Why
A principle with no automatic check decays (rule 3, Enforce principles). Unreadable input never raises an alarm.
