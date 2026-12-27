# Lesson: a costly draft that a gate may refuse is kept on disk first and gets one cheap revise, never a temp file deleted in finally (#3367)
Topics: board-and-github testing

The planner posted its 9 min Opus draft from a temp file that a `finally:` unlinked, so a claim-gate refusal (exit 2, "refused by the evidence gate") threw the draft away and no cards were filed (#3367).

Rule: write expensive output to a named state file before the step that can refuse it. On a refusal the gate itself names (its "  - " reason lines in `tools/claim_gate.py` `require()`), make one short revise call with only the draft and the reasons, post once more, and stop: a second refusal is logged with its reasons, not retried. Name the extra timeout and check the sum against the job's RuntimeMaxSec in code (`assert` in `modules/runner/start-planner-run`).

Check: `bash tests/test_planner_gate_revise.sh`.
