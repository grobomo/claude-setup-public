# 0297: an outside gate checks the manager against all written rules (#4323)
<!-- Index: 0297 Outside rule gate for the manager (#4323) || extend audit-manager-day with a since-last-run mode -->

Topics: workers deploy-and-services

Status: accepted (the user's request, 2026-12-30; plan only, nothing built yet)

## Context
The user, 2026-12-30 10:55 CST: "We need an enforcement gate outside of the manager that monitors what it's doing and reminds it of these rules when they're broken". At 10:56: "It enforces all rules not just those". "Those" are the 4 fixed rules of the office watchdog layer 1 (dl-75f395f5), which is separate.

Already there: tools/audit-manager-day (#1156) checks all rules once a day from PRs, comments and new decisions, and tells nobody. Decision 0201 set its clock timeout to 600 from measured runs. Decision 0123 (the manager delegates, not does) is a rule it should catch but cannot see being broken, because it never reads tool calls.

## Options
1. Hooks in the manager's session. Deterministic, but inside the manager: it can change them, and each rule needs code.
2. A new separate gate tool. Duplicates the rule reading, read-only tool list and digest of audit-manager-day.
3. Extend audit-manager-day with a since-last-run mode, run hourly by the clock, reading the manager's tool calls too, delivering one desk item per finding.

## Choice
Option 3. Full design: wiki/plans/outside-manager-rule-gate.md.

## Why
- Rules stay text in the files the user already edits, so a new rule needs no gate change.
- It runs outside the manager's session from the clock, so the manager cannot turn it off.
- It reuses a read-only tool list and a daily file that already exist.
- Delivery is a secretary desk item, not a push and not a GitHub comment (user rule 2026-12-28).
- A finding must quote its rule from a real file, which limits invented rules.
- Wrong findings lead to clearer rule text, never silencing.

## Consequences
Cost is a new hourly judge call, capped per run and per week (numbers in the plan; the weekly cap is a starting guess until phase 3 measures it). CODEOWNERS protection of the gate files is an open question for the manager. Hooks stay the right tool for fixed rules (layer 1).
