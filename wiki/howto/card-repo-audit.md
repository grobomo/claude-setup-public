# How to run the card-repo audit
<!-- Index: Card-repo audit || find tools that read cards from a hard-coded repo (#1687) -->

B9b of #1420 (decision 0139): tools must name the card repo through board_repo (`full_ref`, or the manager-repo resolver from #1686), not a bare REPO variable or a literal OWNER/REPO.

Run `tools/check-card-repo-audit` (`--list` prints the offenders). A tool offends when its code (full-line comments ignored) calls `gh issue view|list|comment|edit|create|close|reopen`, `gh project` or `gh api repos/.../issues`, and either names a literal repo or never mentions board_repo/full_ref/manager_repo. It is a grep, so it can over-report (a usage string in a heredoc counts); the allowlist reason can say so.

Exit 1 means a new offender (convert it, do not allowlist it) or a stale allowlist line (the tool was converted: delete the line). Allowlist: `tools/card-repo-audit.allowlist`, one `path: reason` per line. Executable files (and *.py, *.sh) under `modules/` are scanned too (#1702); their allowlist is `tools/card-repo-audit-modules.allowlist`, same format and rules. Test: `tests/test_check_card_repo_audit.sh`.

## Offenders today (tools/; modules/ ones are in the modules allowlist) (follow-up B9b conversions)
- tools/audit-manager-day
- tools/board
- tools/deploy-main
- tools/dispatch-queued-cards
- tools/file-ux-walk-card
- tools/read-card
- tools/report-l1-dispatch
- tools/route-merge-green-prs
- tools/route-start
- tools/unblock-cards
- tools/write-qa-notes

Each conversion card removes its line from the allowlist in the same PR.
