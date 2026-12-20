# 0069: "Needs decision" is the manager's; "Needs approval" is the user's
<!-- Index: 0069 "Needs decision" is the manager's; "Needs approval" the user's (#559) || accepted -->

Status: accepted (2026-12-15, user on #559)

## Context
The app grouped every open question as "Needs you". The user (#559) asked: rename it "Needs decision", let the manager make all decisions (each with a card and a decision record), and put gsu runs and deploy approvals under a new "Needs approval" status.

## Options
1. Rename the GitHub project status options ("Waiting on user", "Pending approval").
2. Keep the internal status names; change what the app shows (shown_status) and the manager's rules.

## Choice
Option 2.

## Why
- The user reads the app, not the raw status field.
- Renaming single-select options through the API replaces the option list and can reset card statuses; 40+ code references would change at once. Option 2 is one function plus labels, and is easy to revert.
- Option 1 stays open if the user asks for it.

## Consequences
- The manager answers non-approval asks itself, with a decision record; the user overrides by commenting.
- Only gsu runs, deploy taps, new secrets or security boundaries, and irreversible steps go to the user ("Pending approval", shown "Needs approval").
- Supersedes the "ask the user" habit for decisions; 0068 (manager merges protected PRs) stands.

Plan: wiki/plans/450-needs-decision-approval.md
