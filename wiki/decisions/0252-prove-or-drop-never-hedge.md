# 0252: Prove or drop an unproven claim, never hedge it (#3641)
<!-- Index: 0252 Prove or drop, never hedge || accepted, part of #1728 -->
Topics: board-and-github wiki-and-docs

Status: accepted 2026-12-27.

## Context
The planner brief and the revise() prompt of modules/runner/start-planner-run told the planner to write a claim the evidence gate refused as "I think ...". The user said: "no 'I think' statements that prove nothing". A hedge passes the gate and proves nothing, so the post still carries an unproven claim.

## Options
1. Keep the "I think" rule (lesson 1728-claims-the-gate-can-check).
2. Drop the claim: a fact quotes a whole line with its path:line, any other claim is removed, an unknown is written as "Not checked: X; test: Y".
3. Refuse the whole post when it holds an unproven claim.

## Choice
Option 2. The brief says so, the revise prompt says to drop the sentences the refusal reasons name, and start-planner-run drops any sentence with "I think" from the revised post before it goes on.

## Why
- The user's words: no 'I think' statements that prove nothing.
- Option 3 loses the proven lines too, and a refused post is lost.
- "Not checked: X; test: Y" tells the reader what is unknown and how to find out.
- Supersedes the "I think" rule of lesson 1728-claims-the-gate-can-check (the "reads as I think" part of its Check line and the heading rule). Test: tests/runner/test_planner_prove_or_drop.py.
