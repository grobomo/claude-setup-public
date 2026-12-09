# Claude usage

Generated 2026-12-09 17:00 CST by modules/claude/usage/report-claude-usage.py (#72).
Read = the session re-read on every reply (cache reads); it is
the main cost driver; k/rep = average context size (k tokens) (the number
to watch when testing a smaller context, #72). Week % = highest
weekly limit seen that day.

![Tokens read per day](usage-chart.svg)

| Day | Reply | Read M | k/rep | Wk% |
|---|---|---|---|---|
| 12-09 | 1131 | 72 | 64 | 28 |
| 12-08 | 1851 | 293 | 158 | 99 |
| 12-07 | 1521 | 298 | 196 |  |
| 12-06 | 1452 | 240 | 165 |  |
| 12-05 | 262 | 42 | 161 |  |

## Hand-overs (#78)

Each = GitHub item(s) given to
Claude in one go. Wait = minutes
from comment to hand-over; k/hand
= k tokens read until closed
(medians).

| Day | Hand | Wait | k/hand |
|---|---|---|---|
| 12-09 | 45 | 12 | 545 |
| 12-08 | 99 | 5 | 687 |
| 12-07 | 30 | 2 | 471 |

Weekly limit now: 28% (as of 12-09 16:54); resets Tue 19:00 CST.
