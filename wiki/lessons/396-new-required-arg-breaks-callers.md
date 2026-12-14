# Lesson: a new required argument breaks every automatic caller (#396)

Making `board verify` demand test steps would have silently stopped the two routers that call it after a merge (exit 2, card stuck in Queued). grep for every caller first, then give automatic callers an explicit, named opt-out (`--no-test REASON`) instead of a hidden default.

Check: `grep -rn "board.*verify" tools/ tests/` lists all callers; their tests pin the exact arguments.
