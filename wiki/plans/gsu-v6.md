# Plan: gsu v6: watch, decision gates, cancel (#70)
<!-- Index: gsu v6: watch, decision gates, cancel || draft, #70 -->

Status: done 2026-12-08 (accepted by the user, #70: "Yes"; built and installed, gates and stop file live). Builds on
[0030](../decisions/0030-gsu-run-only.md) (gsu-run only).

Built 2026-12-08: v6 code + tests 27-35; CI pending,
then install by gsu.

## Ask (user, #70)
"give your user the ability to monitor and react to gsu output ...
decision gates into gsu that we can build into the plan and preapprove
both options ahead of time ... give your user the ability to cancel a
gsu run if it hangs or causes a problem".

## Design (draft)
1. Watch: gsu writes each step's output to a root-owned log that
   Claude can read, not write (group read). `gsu-run-private` steps
   are NOT logged (FSS-style secrets stay on the user's screen).
2. Gates: `$ gsu-check CMD` runs a check; then exactly one of two
   blocks runs: lines under `$ gsu-if-ok` or under `$ gsu-if-fail`.
   Both blocks are shown before "yes". One level only, no nesting,
   no loops: the user can read the whole tree on a phone.
3. Cancel: Claude can create a stop file (one dir writable by
   Claude's group). gsu checks it between steps, and kills the running
   step. Claude can only STOP: never start, add or change a step.
4. Hang guard: every step has a time limit (default 10 min; a plan
   line can set more). Over it: killed, rest skipped, audit says so.

## Tests (before building, must fail on v5)
Gate picks the right block (both ways); stop file stops between and
during steps; time limit kills; private steps never reach the log;
Claude cannot write the log or the plan copy.
