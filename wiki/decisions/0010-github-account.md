# 0010 Claude uses the user's dedicated account "USER"
<!-- Index: 0010 Claude uses the user's account USER -->

Date: 2026-12-06. Status: accepted (user). Supersedes [0004](0004-bot-github-account.md).

## Context

The user has a GitHub account, `USER`, set aside for Claude projects, and gave Claude
full use of it, accepting some extra risk. It holds 89 repos, many stale from a past job.

## Decision

- gh is logged in as `USER` on the server, with scopes `repo`, `workflow`, `read:org`,
  `gist`. **No `delete_repo`**: a mistake cannot delete repos. Add scopes later only when a
  task needs them (`gh auth refresh -s <scope>`).
- The token is stored in `~/.config/gh/hosts.yml` (plain text, mode 600; no keyring on a
  headless server). It is **excluded from backups**; re-login on a new server.
- gh itself: official release v2.106.0 installed to `~/.local/bin` (no sudo), checksum
  verified, and build provenance verified with `gh attestation verify` (built by
  `cli/cli`'s own release workflow). Chosen over the newest release (2 days old) as a
  cooldown against compromised releases.

## Safety rules

1. Claude changes only repos it created, or repos the user names. Existing repos are
   read-only unless the user says otherwise.
2. Public repos never get a self-hosted runner, and never the `claude-managed` topic
   (strangers can open issues there; prompt-injection risk).
3. Nothing private goes into public repos: scan for IPs, usernames, hostnames, emails first.

## Open

User and Claude share one identity, so "act only on the user's comments" cannot use the
author name. Options: the user writes issues from a personal account, or Claude marks every
comment it writes with `[claude]`. User to decide.
Resolved 2026-12-06 by [0011](0011-mark-claude-comments.md).
