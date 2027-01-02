# 0342: an independent reviewer for self-change PRs (#4843)
<!-- Index: 0342 Independent reviewer for self-change PRs (#4843) -->

Topics: workers testing
Status: accepted, 2027-01-01. Supersedes point 2 of 0302 (the reviewer never approves its own change stays true; "keeps needs-main-review for the manager" does not).

## Context
RCA 0206: six PRs waited for a hand review the user banned.

## Options
1. Manager reviews by hand (banned).
2. tools/review-worker-pr approves its own change (no independence).
3. A second tool with its own code, prompt and rubric.

## Choice
3. tools/review-self-change-pr N: deterministic scan of the diff first (deleted files, lowered constants, continue-on-error, || true, --no-verify: refuse), then CI at head must be green (PR code never runs here, 0302 point 1), then a fresh `claude -p` with the rubric wiki/howto/review-self-change-prs.md. Only "ok" from every stage calls tools/approve-pr, unchanged. Any error, timeout or odd output refuses. Its own files are in the self-change set: it never approves a change to itself, so those PRs still need a person.

Sources: docs.github.com securely-using-pull_request_target; docs.github.com about-code-owners; Cortex rule appsec-cicd-187.

## Why
Two independent checks replace one human look, with a deterministic floor the model cannot talk past.

## Undo
Revert the PR; 0302 point 2 applies again.
