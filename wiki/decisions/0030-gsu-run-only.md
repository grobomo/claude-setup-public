# 0030: gsu-run only: Claude never holds sudo
<!-- Index: 0030: gsu-run only: Claude never holds sudo -->

Status: accepted 2026-12-08 (user on claude-comms#70: "yes gsu only").
Supersedes the `$ sudo` window part of [0013](0013-narrow-sudo-for-fixed-scripts.md)
and [0027](0027-gsu-runs-approved-steps.md).

## Context
gsu v4 can run plan lines itself (`$ gsu-run`) after the user's yes.
Until now Claude also got a timed sudo window for `$ sudo` lines.

## Choice
Every root command is a `$ gsu-run` (or `-private`, `gsu-pause`) line
the user read; gsu runs it once, in order, first failure stops the
rest. No sudo window for Claude. Cost: work that needs judgment between
steps takes more than one gsu round.

## Follow-ups
- gsu v5 (refuse a used plan, #71) installs with the next plan.
- Later: gsu refuses `$ sudo` lines (window code kept until then).
- #8: the claude Unix user needs no sudo rule at all.
