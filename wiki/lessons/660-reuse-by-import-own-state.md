# Lesson: reuse a reader that keeps deltas by importing it with your own state file (#660)

The router needed the OOM counter deltas that the #638 health check already computes. Copying the code would drift; calling the check would consume its deltas (it saves "last seen" values). Importing `measure(limit, state, warn)` and passing a separate state dict gives each caller its own baseline.

Rule: when a reader keeps "since last run" state, make the state a parameter and give every consumer its own copy.

Check: `bash tests/test_route_admission.sh` (B3/B4: delta, then counter reset).
