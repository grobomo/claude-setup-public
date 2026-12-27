# claude/second-claude-user

Tools for a second Claude account on the same server (#107).

- `login-github-with-token.sh`: log the current user into the
  GitHub CLI with a token typed hidden; then `gh auth setup-git`
  and `gh auth status`. Run as that user:
  `sudo -iu USER login-github-with-token.sh`
  (installed for USER by a gsu plan).

- `login-claude-with-setup-token.sh`: give the current user a
  1-year Claude login (`claude setup-token`) without the token
  reaching the screen, a log or anyone else (#262). The screen shows
  only the https link; the token goes to
  `~/.config/claude-setup/claude-oauth-token` (0600) and one
  `~/.bash_profile` line exports `CLAUDE_CODE_OAUTH_TOKEN`. Then a
  one-call login check. Run from a gsu plan, as that user:
  `$ gsu-ask runuser -l USER -c PATH/login-claude-with-setup-token.sh`

- `renew-claude-logins-root.sh`: run as root from a gsu batch
  (#3382). For the manager account and claude2: run the login
  script in a login shell, then show `claude auth status` from a
  login shell too. Stops at the first failure.

- `tests/`: `sh tests/test_login_github_with_token.sh` (fake gh),
  `sh tests/test_login_claude_with_setup_token.sh` (fake claude).

Same rules for both agents: `tools/sync-worker-rules` compares
my `~/.claude/CLAUDE.md` with claude2's (via `tools/as-claude2`).
Exit 0 same, 1 missing or drifted, 2 usage. `--fix` copies mine
over (temp file, then rename). Test:
`sh tests/test_sync_worker_rules.sh` (fake worker HOME).
