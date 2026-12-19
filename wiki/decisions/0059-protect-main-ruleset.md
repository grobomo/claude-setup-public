# 0059 Protect main with a ruleset (#354)
<!-- Index: 0059 Protect main with a ruleset: no delete, no force push (#354) || accepted -->

Status: accepted, 2026-12-14

## Context

main had no protection at all (no ruleset, no branch
protection). The manager and all workers use the owner's
token, so any of them could delete or force-push main by
mistake. The user asked (#354) whether main can be
protected without separate worker accounts, and whether a
deleted main can be restored.

## Options

1. Separate worker accounts, PR-only, plus required
   reviews. Strongest, but needs the user to create
   accounts (still open on #354).
2. Repository ruleset: restrict deletions + block force
   pushes, empty bypass list. No new accounts.
3. Nothing; rely on restore from clones.

## Choice

Option 2 now; option 1 stays open on #354.
Ruleset "protect-main" targets ~DEFAULT_BRANCH with rules
`deletion` and `non_fast_forward`, bypass list empty, so
it binds the owner token too.

## Why

- Removes the two unrecoverable-by-GitHub mistakes
  (delete, history rewrite) at zero cost.
- Squash merges via `gh pr merge` are fast-forwards on
  main, so normal work is unaffected.
- Reversible: delete the ruleset in Settings -> Rules.

## Evidence

- Test ruleset on a throwaway branch: owner token got
  HTTP 422 "Cannot delete this branch"; branch remained.
- `gh api repos/OWNER/REPO/rules/branches/main` lists
  `deletion` and `non_fast_forward`.

## Restore if main is lost anyway

Every clone (workers' clones, CI checkouts) holds main.
From any clone with the latest main:

    git push origin SHA:refs/heads/main

Source: docs.github.com, "Available rules for rulesets"
https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets
