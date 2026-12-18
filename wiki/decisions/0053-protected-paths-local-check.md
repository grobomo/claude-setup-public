# 0053: protected paths: one list in CODEOWNERS, a local check is the guard
<!-- Index: 0053 Protected paths: one list, a local check || accepted -->

Status: accepted 2026-12-13 (claude2, card #285). Builds on [0052](0052-workers-have-full-control.md), plan [workers-do-all-work.md](../plans/workers-do-all-work.md) step 2.

## Context
Step 3 lets a worker merge its own PR. A PR that changes the guards (gsu, sudoers writers, routing, review, stop rules, CI) must never be self-merged. The plan asks for CODEOWNERS plus a branch rule.

Facts found on 2026-12-13 (command output, this server):
- Worker accounts push with the same GitHub login as the repo owner (`gh api user` equals the repo owner). GitHub sends a code owner review request to the owner, but an author cannot approve their own PR (from memory, not in the fetched docs), so a "require code owner review" rule cannot tell a worker from the user.
- The workers' token cannot read the branch protection (`gh api .../branches/main/protection` -> 403), so a worker cannot check or set the rule.

## Options
1. Branch rule only. Not enough: the same login means the rule does not tell a worker from the user.
2. A local check only, with its own path list. The list would then live in two places (it and CODEOWNERS) and drift.
3. CODEOWNERS is the one list. `tools/check-protected-paths` reads it from the trusted main tree, and self-merge runs it. The branch rule is a second layer once worker logins are separate.

## Choice
Option 3.

## Why
- One list, so the docs, GitHub and the check cannot disagree.
- The check reads the list from main, never from the PR, so a PR cannot shrink its own list. It fails closed: a line it cannot parse means "do not merge".
- The owner in CODEOWNERS is a placeholder (`@REPO-OWNER`), because writing rule 8 forbids usernames in files. GitHub ignores an owner that does not exist (docs, about-code-owners). The user sets the real owner, see [howto/protect-guard-paths.md](../howto/protect-guard-paths.md).
