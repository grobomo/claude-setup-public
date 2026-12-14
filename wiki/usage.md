# Claude usage

Generated 2026-12-14 00:01 CST by modules/claude/usage/report-claude-usage.py (#72).
Read = the session re-read on every reply (cache reads); it is
the main cost driver; k/rep = average context size (k tokens) (the number
to watch when testing a smaller context, #72). Week % = highest
weekly limit seen that day.

![Tokens read per day](usage-chart.svg)

| Day | Reply | Read M | k/rep | Wk% |
|---|---|---|---|---|
| 12-14 | 6 | 0 | 50 |  |
| 12-13 | 4562 | 291 | 63 | 52 |
| 12-12 | 5611 | 361 | 64 | 33 |
| 12-11 | 4573 | 297 | 64 | 18 |
| 12-10 | 3044 | 202 | 66 | 63 |
| 12-09 | 2781 | 182 | 65 | 50 |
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
| 12-13 | 158 | 9 | 164 |
| 12-12 | 234 | 6 | 243 |
| 12-11 | 192 | 11 | 278 |
| 12-10 | 103 | 6 | 438 |
| 12-09 | 105 | 13 | 554 |
| 12-08 | 99 | 5 | 687 |
| 12-07 | 30 | 2 | 471 |

Weekly limit now: 52% (as of 12-13 23:52); resets Tue 19:00 CST.
