# 0123: the manager delegates work; it does not do it (#1395)
<!-- Index: 0123 The manager delegates work; it does not do it (#1395) -->

Topics: workers

Status: accepted (the user's direction on #1395, 2026-12-18)

## Context
On #1395 the user asked: "When manager is tasked with something, avoid doing it yourself like a human manager would also avoid extra work. Delegate to an agent that runs scripts and reports back to you. Similar to hiring a new employee rather than taking on a task yourself."

The manager still did digging by hand: reading logs, checking PR states, researching QA notes. That time is spent while workers wait for reviews, and the manager's context fills with tool output instead of decisions.

## Options
- (a) Keep doing small tasks by hand. Fast for one command, but it adds up and it is the pattern the user named.
- (b) Delegate everything, even one-command checks. A subagent starts cold and costs more tokens than the check (token-saving rule).
- (c) Delegate by kind of work, with a size threshold. Chosen.

## Choice
Before starting a task, the manager asks "who should do this?":
1. A build or a fix -> a worker card (`tools/board add`, spec starts "Plan:"). Already the rule (#275).
2. A check that will come back -> a script or a timer step that reports by itself (log line, alarm, secretary item). The manager reads the report.
3. A one-off investigation that needs more than about 3 tool calls (log digging, "why was X idle", status of a plan) -> a subagent with a clear question; it returns a short report.
4. The manager keeps only: decisions (cards + ADRs), PR review verdicts, replies to the user, and fixing the delegation system itself when it breaks.

A one-command check stays with the manager; spawning for it costs more than it saves.

## Why
- The user's direction, and it matches the "manager-only" role (#275): watch and correct, not do.
- Reports keep the manager's context small, so sessions last longer and handoffs are cleaner.
- When the manager catches itself doing step 3 by hand again, that is a sign the work should become a script (step 2).

## How to check it works
The daily auditor (#1156) can count manager tool calls per session that are not reviews, replies or board writes. Falling numbers mean the rule holds. Not built yet; a follow-up card if the count is wanted.

Community research (rule 7): not done. This records the user's own principle, not a choice the manager offered.
