# Research: one account for many claude -p runs, or one per slot (#3385)
<!-- Index: One account or many for parallel claude -p runs || recommendation + draft decision (#3385) -->

Question: should parallel `claude -p` runs share one login, or get one per slot or project? And how do parallel runs share lessons; does per-run auto memory lose learning?

## Summary

Keep one account per role (manager, worker pool), not one per run. Separate config dirs only where a token race is seen. Share lessons through git (wiki/lessons, worker-notes), never through auto memory. A per-run auto memory dir loses nothing that git does not already carry.
Sources: https://code.claude.com/docs/en/authentication, https://code.claude.com/docs/en/memory, wiki/howto/claude-p-memory-scope-spike.md, wiki/lessons/README.md

## Findings

1. One config dir holds one login. Each `CLAUDE_CONFIG_DIR` has its own settings, history and login, so a dir per account is the documented way to run several accounts.
Sources: https://code.claude.com/docs/en/authentication (section "Log in with multiple accounts")

2. Credentials live in `.credentials.json` under the config dir on Linux. Every run that shares the dir shares the file and its refresh token.
Sources: https://code.claude.com/docs/en/authentication (section "Credential management")

3. For unattended runs the docs offer a one-year token from `claude setup-token`, set as `CLAUDE_CODE_OAUTH_TOKEN`. It is read from the environment, so many runs can use one token without writing the credentials file. It needs a paid plan.
Sources: https://code.claude.com/docs/en/authentication (section "Generate a long-lived token")

4. A stored login ends on a date; `claude auth status --text` shows it and using Claude Code does not extend it. This is the cost of one login per slot: more logins to renew.
Sources: https://code.claude.com/docs/en/authentication (section "Check when a stored login ends")

5. Auto memory is per git repository: all worktrees and subdirectories of one repo share one memory dir. `autoMemoryDirectory` (any settings scope, including `--settings`) moves it.
Sources: https://code.claude.com/docs/en/memory (section "Auto memory")

6. Only the first 200 lines or 25KB of MEMORY.md load at session start, so auto memory is a small, lossy store, not a shared knowledge base.
Sources: https://code.claude.com/docs/en/memory (section "CLAUDE.md vs auto memory")

7. CLAUDE.md and committed `.claude/settings.json` reach everyone who clones the repo; `.claude/settings.local.json` and user settings do not.
Sources: https://code.claude.com/docs/en/settings (section "Settings files and who they affect")

8. Measured here: with the `autoMemoryDirectory` key a run does not see another run's note; env vars alone do not separate memory.
Sources: wiki/howto/claude-p-memory-scope-spike.md

## Community opinion (not official docs)

- Many concurrent sessions on one login race on the single-use refresh token; reporters saw forced re-login.
Sources (community opinion, not official docs): anthropics/claude-code#43392 (closed as duplicate 2026-05-08; a comment says a cross-process lock on credential writes was added in v2.1.136), anthropics/claude-code#54443 (HTTP 400 on refresh, closed not planned 2026-08-15)
- Separate config dirs did not isolate the macOS Keychain entry. This server is Linux, where the file under the config dir is used (finding 2), so it does not apply here.
Sources (community opinion, not official docs): anthropics/claude-code#70697 (closed as duplicate 2026-06-28)
- Reddit: not checked (no access; no query asked).

## How parallel runs share lessons

Through the repo, not through memory: a run writes a Lesson file (wiki/lessons/), reviewers add wiki/worker-notes.md entries, and every run reads those first. They arrive by merge, so they are reviewed, versioned and visible to the user. Auto memory is private to one dir and capped at 200 lines.
Sources: wiki/lessons/README.md, wiki/worker-notes.md, https://code.claude.com/docs/en/memory (section "Auto memory")

## Does per-run auto memory lose learning?

Not for lessons that matter, because those are written to git. What it loses is small habits a run noted for itself. Per-run dirs also stop a bad note from one run steering the next ones, and the spike shows `autoMemoryDirectory` isolates reliably. If a note is worth keeping, the run writes it as a Lesson.
Sources: wiki/howto/claude-p-memory-scope-spike.md, https://code.claude.com/docs/en/memory (section "CLAUDE.md vs auto memory")

## Recommendation

1. Logins: one per role. A token for the whole pool via `CLAUDE_CODE_OAUTH_TOKEN` (finding 3) avoids credential-file writes and so the refresh race.
2. Split a login (own `CLAUDE_CONFIG_DIR`) only when re-login failures appear in the logs with many runs at once.
3. Memory: per-run `autoMemoryDirectory`; lessons through git.
4. Do not create an account per project: it adds renewals (finding 4) and shares nothing useful.
Sources: https://code.claude.com/docs/en/authentication (sections "Generate a long-lived token", "Check when a stored login ends"), https://code.claude.com/docs/en/memory, anthropics/claude-code#43392

Not proven: how many concurrent runs one subscription login handles before rate limits; no number is measured here. Draft decision: [decision 0235](../decisions/0235-one-account-many-claude-runs.md).
