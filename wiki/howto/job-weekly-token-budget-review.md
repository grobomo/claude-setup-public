# Job: weekly-token-budget-review
<!-- Index: Job weekly-token-budget-review || Monday token budget review: one card per waste sign (#4008) -->

Code: `modules/clock/user-jobs.d/weekly-token-budget-review`. Decision 0278.

- Does: reads the last 7 days of session logs and usage-limits.csv; prints top agents, top sessions and the peak weekly percent; files one card per waste sign (max 3, biggest saving first).
- When: daily 05:30 America/Chicago; does nothing unless Monday.
- Signs: repeat_call (3+), hook_block (3+), refused_post (3+), idle_poll (5+).
- Log: the cleanups journal. Turn off: remove the .json in a reviewed PR.
