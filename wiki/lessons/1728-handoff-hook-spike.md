# Lesson: prove a threshold hook with a tiny limit plus a never-reached control, not a full-size run (#2735)
Topics: testing workers

The 70k handoff question (#1728) did not need a 70k run. `tools/spike-claude-p-handoff` sets LIMIT=1, so a 16k-token run crosses it, and the hook stopped the run (`terminal_reason: hook_stopped`). A second run with a limit no run reaches completed normally, which shows the stop came from the limit check and not from something else. Cost: two cents-sized calls instead of a long run.

- Pattern: real system, low threshold, plus a control with the threshold out of reach. Cover the exact boundary (69999 vs 70000) in a stub test.
- Gotcha: say what stays unproven (the live count near 70k was not observed) instead of letting the low-limit run stand in for it silently.
- Pin a written result to its evidence: the test compares the howto's `Stated result:` with the pasted `result:` line, so an edited verdict without new output fails.
