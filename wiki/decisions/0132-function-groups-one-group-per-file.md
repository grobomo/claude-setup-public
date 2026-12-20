# 0132: six function groups, every file has exactly one (#1421)
<!-- Index: ADR 0132: six function groups, one group per file || draft, #1421 -->

Topics: general

Status: proposed (draft with the plan [organize-by-function](../plans/organize-by-function.md); accepted when the manager accepts the plan)

## Context
133 entries sit flat in tools/ and 19 module folders hold the rest; the names say what a file is, not what the system does for the user. #1418 asked for six functional groups.

## Options
- (a) Keep the layout, add only a manifest and map: zero risk, folders still mislead.
- (b) Tag files with several groups: honest for mixed files, but a map with repeats says nothing and the check cannot say "no group".
- (c) Exactly one group per file, enforced by a check; folders may follow later.

## Choice
(c). Groups: temporal, resiliency, coding, organization, sharing, agent-management. Rule: every tracked file under tools/, modules/ and tests/ has exactly one group in `groups.tsv`; a new file without one fails the test. A file serving two groups takes the group of the reason it was written. Agent management is its own group, not a tag (reasons in the plan, section 4). Folders do not have to move to follow the rule: moving is a later, reversible step.

## Why
One group per file makes the check mechanical and the map readable on a phone. Naming the groups after what the system does for the user is the feature-first side of the package-by-feature advice (see the plan's research).

## Limit
The meaning of "temporal" is my reading of the card; if the user meant otherwise, supersede this record with new names (do not edit it). Files that really belong to two groups will feel wrong in one.
