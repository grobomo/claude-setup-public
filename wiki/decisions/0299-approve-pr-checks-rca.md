# Decision 0299: approve-pr runs the rca check (#4337)
<!-- Index: Decision 0299: approve-pr runs the rca check || supplements 0276 -->

Status: accepted. Supplements 0276 (does not change it).
Topics: workers testing

## Context
0276 put the RCA gate in tools/grade-worker-pr. PR 3702 (protected) still
merged on a manager OK with no RCA line: the auto-review said
needs-main-review, so the rca finding reached no one.

## Options
1. Leave it to the grader and the manager's eyes. Failed once.
2. tools/approve-pr loads rca_problem from tools/grade-worker-pr and
   refuses (exit 8, nothing written) on a problem.

## Choice
Option 2, with --over-rca "reason" to override on purpose, like
--over-changes. The trail comment then reads "Manager: OK over rca".

## Why
The manager OK is the last gate before a protected merge; it must apply
the same rule text as the grader, by importing it, not copying it.
