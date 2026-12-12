# claude/second-claude-user

Tools for a second Claude account on the same server (#107).

- `login-github-with-token.sh`: log the current user into the
  GitHub CLI with a token typed hidden; then `gh auth setup-git`
  and `gh auth status`. Run as that user:
  `sudo -iu USER login-github-with-token.sh`
  (installed for USER by a gsu plan).

Test: `sh tests/test_login_github_with_token.sh` (fake gh).

Same rules for both agents: `tools/sync-worker-rules` compares
my `~/.claude/CLAUDE.md` with claude2's (via `tools/as-claude2`).
Exit 0 same, 1 missing or drifted, 2 usage. `--fix` copies mine
over (temp file, then rename). Test:
`sh tests/test_sync_worker_rules.sh` (fake worker HOME).
