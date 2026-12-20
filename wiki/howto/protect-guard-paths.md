# Protect the guard paths (#285)
<!-- Index: Protect the guard paths || CODEOWNERS list, the self-merge check, the branch rule (#285) -->

Some files hold the guards that keep worker Claudes safe: gsu, scripts that write sudoers, routing and review tools, stop rules, CI. A PR that touches one of them is never self-merged. The manager reviews it (decision 0068). Decision: [0053](../decisions/0053-protected-paths-local-check.md).

## The list

`.github/CODEOWNERS` is the only list. Add or remove a path there (that PR is itself protected). Syntax subset: every pattern starts with `/`; `*` = one name part; `**` = any depth; a trailing `/` = everything under that folder. No `!`, `[`, `\`: GitHub does not support them in CODEOWNERS ([docs](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners)), and the checker refuses them.

## Layer 1: the local check (active now)

Self-merge (plan step 3) runs this and merges only on exit 0:

```
B=origin/main...HEAD
O="--name-only --no-renames"
F=/tmp/changed-files
git diff $O $B >$F
tools/check-protected-paths <$F
```

`--no-renames` lists a moved file as deleted plus added, so moving a guard away is caught too.

- exit 0: no protected path.
- exit 1: prints `protected: PATH`. Do not self-merge. Start the PR body with "Protected path: needs the manager's OK (decision [0068](../decisions/0068-manager-merges-protected-prs.md))".
- exit 2: bad input or an unreadable list. Do not self-merge.

Check it works: `bash tests/test_check_protected_paths.sh` ends with `fail=0`.

## Layer 2: the GitHub branch rule (user, later)

Not active yet, for two reasons:

1. CODEOWNERS names `@REPO-OWNER`, a placeholder (no usernames in files, rule 8). GitHub assigns no code owner for an owner that does not exist (docs above).
2. Workers push with the user's own GitHub login. GitHub does not let an author approve their own PR, so the rule cannot tell a worker from the user. It helps only once each worker has its own login (see #276).

When both are settled, the user (repo admin) does this in the GitHub web page: Settings -> Rules -> Rulesets -> New branch ruleset. Target `main`. Tick "Require a pull request before merging" and, under it, require review from Code Owners. Leave the bypass list empty. ([docs](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets))
