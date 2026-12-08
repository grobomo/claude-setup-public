# Claude usage

Generated 2026-12-08 16:01 CST by modules/claude/usage/report-claude-usage.py (#72).
Read = the session re-read on every reply (cache reads); it is
the main cost driver; k/rep = average context size (k tokens) (the number
to watch when testing a smaller context, #72). Week % = highest
weekly limit seen that day.

![Tokens read per day](usage-chart.svg)

| Day | Reply | Read M | k/rep | Wk% |
|---|---|---|---|---|
| 12-08 | 1048 | 213 | 203 | 98 |
| 12-07 | 1521 | 298 | 196 |  |
| 12-06 | 1452 | 240 | 165 |  |
| 12-05 | 262 | 42 | 161 |  |

Weekly limit now: 98% (as of 12-08 15:58); resets Tue 19:00 CST.
