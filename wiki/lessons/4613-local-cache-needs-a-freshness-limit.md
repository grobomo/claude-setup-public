# Lesson: a check that reads a local cache needs a freshness limit and a "too old means no signal" rule (#4613)
Topics: board-and-github workers

The P0 approval-age watch read the board's cards-v2.json with no age limit, so an 8 h old copy drove its alarm. Rule: before trusting a cache, check its mtime; refresh it, or, if that fails, report nothing rather than alarm on old data. Also count "time in a state" from the state change, not from a generic "updated" field that any edit resets (RCA 0146).
