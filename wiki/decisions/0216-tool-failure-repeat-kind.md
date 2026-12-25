# 0216: Repeated tool failures get their own pain kind, tool_failure_repeat (#3025)
<!-- Index: 0216 Pain kind tool_failure_repeat for repeated tool failures -->
Topics: testing

Status: accepted (manager decides, decision 0069; card #3025, part of #1728).

## Context
modules/hooks/failure-counter.py (#3016) raises `--kind tool_failure_repeat` on the 2nd identical tool failure. modules/pain/catalog.json had no such kind, so the responder's plan() fell back to `unknown_kind` and sent every case to the manager with diagnose-only.

## Options
- (a) Make the hook raise `hook_deny_repeat`, the nearest existing kind.
- (b) Add a new kind `tool_failure_repeat`; keep `hook_deny_repeat` for hook denials.

## Choice
(b): owner runner, runbook retry-task, sensor null (the hook calls pain-raise itself), settle_s 120, deadline_min 30, severity 1, groupable, modelled on `hook_deny_repeat`.

## Why
A failed tool call and a denied tool call have different causes; one kind for both would merge unrelated cases under one fingerprint and hide which one repeats. New test tests/pain/test_raised_kinds_in_catalog.py checks every literal `--kind` in tools/ and modules/ against the catalog, so the next mismatch fails before merge.
