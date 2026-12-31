# 0327: the report schema only on card runs
<!-- Index: 0327 Report schema only on card runs || #4681, RCA 0164 -->
Topics: workers

Status: accepted. Narrows #4519.

## Context
RCA 0164: #4519 started every worker run with `--json-schema HANDOFF_SCHEMA`. With the flag, the reply goes to `structured_output` (code.claude.com/docs/en/headless, "Get structured output": "in the `structured_output` field"), so a split run's cards JSON block never reached `split_make` and 6 splits filed 0 cards. Audit of every run kind tools/route-start starts and what reads its end:
- card, fix, wake runs (key = card number): the router reads the report (`worker_report`). Keep.
- split (`split-N`): `split_make` reads a ```json block from `result`. Broken by the schema.
- assign-step (`assign-step-N`): the router greps the .out for the `ASSIGN-STEP:` line. Same break: a waiting run read as stuck.
- peer-verify: ends with a `PEER-VERIFY:` line; no tool reads it yet, so no harm now, but the same trap.
- review runs (tools/review-worker-pr, modules/review-agent/brief-manager-pr) are not started by route-start; each passes its own schema and reads `structured_output`. Consistent, no change.

## Options
- A (chosen): no schema for any run whose key is not all digits. Each of those prompts already defines its own ending, and its reader already parses it.
- B: a split-specific schema with a `cards` list (and one per run kind). The cards then arrive typed, but split_make, the assign-step reader and their tests all change, and each prompt's ending must be rewritten to match. More code for the same result; can come later if free-text endings break.

## Why
A keeps one output contract per run kind and touches one line. B is a larger change in the middle of a P0 with no reader asking for it.

## Check
tests/test_route_start_split_no_schema.sh: a stub claude that honors --json-schema; a split started by route-start files its card; assign-step and peer-verify start without the flag; card runs keep it.
