# RCA: the token monitor was judged by its cost, not by the usage report it owes (#4736)
<!-- Index: RCA: token monitor judged by cost only || #4736, part of #1728 -->

Found: 2026-12-31, planner draft dl-f7fa9056. Part of #1728.

## Symptom
The user asked for a token monitor: scripts plus "an agent to understand what everything means and report". The manager only weighed the monitor's own token cost and saw a restart trigger (compaction stop), so no report of who spends what existed.

## 5 whys
1. Why no report? Nobody built one; the monitor was a trigger.
2. Why a trigger? The top priority was stopping the compaction loop, so the request was read as "act on tokens".
3. Why not also report? Cost was the only criterion checked for the monitor.
4. Why only cost? No pain-to-fix check asked what the user would read.
5. Why no catch? No test named a compaction loop or a runaway worker in a report.

## Fix
Two layers: tools/report-token-usage (no AI, tested on a fixture day with one loop and one runaway) and a small agent prompt (modules/claude/continuous-work/token-usage-agent.md). The restart trigger (dl-dad06338) stays separate.
