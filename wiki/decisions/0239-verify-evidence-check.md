# 0239: A claim on a card needs evidence a machine can open (#3441, replaces 0086's judging)
<!-- Index: 0239: Verify evidence is checked by the claim gate || supersedes 0086 (#3441) -->
Topics: workers wiki-and-docs

Status: accepted 2026-12-27 (manager, follows #3402: the gate runs on every reply that moves a card, tools/answer-flag:52 and tools/route-cards-to-workers:1391). Supersedes 0086.

## Context
0086 (#825) had the manager judge pass or fail from evidence a watch collected. Since then #1607 and #2017 added `tools/claim-gate`: a reply that claims "done" or "already done" must list evidence (OWNER/REPO#N, a sha, or a repo-relative path:line) and the gate opens each one by machine.

## Options
1. Keep 0086 as the evidence rule: a human reads the watch comment.
2. The claim gate decides whether evidence is acceptable; a watch only collects it.

## Choice
Option 2. What checks Verify evidence now is `tools/claim-gate` (called by tools/answer-flag:52 and, for DONE ALREADY runs, by tools/route-cards-to-workers:1391). A reply without evidence it can open is refused and the card stays with the manager.

## Why
A gate that opens each reference cannot be talked past, and it does not wait for a person. 0086's judging step was the part that needed the manager.

## Limits
`tools/watch-verify` itself is not retired: it still captures evidence for rare conditions, now as a health check (modules/monitoring/health-checks/checks.conf:56, #1890), and its how-to is wiki/howto/watch-verify.md. Only 0086's "the manager still judges" is replaced.
