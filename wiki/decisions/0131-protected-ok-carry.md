# 0131: A protected PR's "Manager: OK" review carries across clean main-merges
<!-- Index: 0131 Protected OK carry || the Manager: OK review survives clean main-merges -->
Topics: security workers

Status: proposed (#1543). Extends 0068; supersedes nothing.

## Context
After a main-merge (merge-chain, update-branch) the head sha changes and the review "Manager: OK" names the old sha. Protected PRs 1254 and 1265 stopped each time and the manager re-checked by hand that the diff was unchanged (#1420). #1334 carried the review by patch-id, which ignores where a line sits and lets own commits after the OK through. #1317 already carries the local .ok file with stricter rules (tools/carry-pr-ok).

## Options
1. Keep patch-id. Looser than the .ok rules.
2. Copy carry-pr-ok's rules into the guard. Two copies drift.
3. The guard calls carry-pr-ok's why_not (one copy).

## Choice
3. With no review on HEAD, the guard takes the newest OK review on an older commit OLD and accepts it only if: OLD is an ancestor of HEAD, every first-parent commit between is a merge whose second parent is on origin/main, and merge-tree of OLD + that main commit has exactly HEAD's tree. A send-back newer than the review still cancels it. It logs "PR N: protected OK carried from OLD7 (clean main-merge)".

## Why it is safe
The reviewed change is the diff of OLD against main. An identical tree means HEAD = OLD plus main's own commits and nothing else: no own commit, no conflict edit, no moved line. What the manager read is what merges. Main's commits are already merged, so reviewed under their own PRs. Any doubt (git error, fetch failure, unreadable comments) refuses, and the manager posts a new OK as today.

## Follow-up (#1545)
The review's author is now checked: the guard counts a "Manager: OK" review only when its author is the manager login, read from MANAGER_LOGIN in the environment or in the untracked board.env (BOARD_CONFIG overrides the path). No login configured = deny with a message that names the setting (fail closed). Applies to exact and carried OKs alike. hand-merge-pr imports the same check(), so it follows.
