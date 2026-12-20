# Plan: three repos (decision 0026, #64)
<!-- Index: Three repos: setup public, setup private, comms (#64) || done, decision 0026 -->

Status: done 2026-12-07 (all 6 steps verified, 22:15 CST). Replaces
[comms-repo.md](comms-repo.md) (two repos), whose steps 1-5 were done.

| Repo | Holds |
|---|---|
| claude-setup-public (now claude-code-server-setup) | code, wiki, CI, heartbeat check + issue |
| claude-setup-private (now claude-setup-personal, archived) | server/, client/ configs; sudo-window audit issues |
| claude-comms | talk (issues, any project), board |

## Steps (one at a time; verify each; changelog row each)
1. Docs: decision 0026, this plan. DONE.
2. DONE 21:34 CST (verified: secretary, ship diff 0, label). Rename public repo -> claude-setup-public. Update board.env
   PUBLIC_REPO, repos.conf; rename label project:claude-code-server-setup
   -> project:claude-setup-public (gh label edit keeps it on issues);
   check secret PII_DENYLIST still there; ship --plan works.
3. DONE 21:45 CST (snapshot + audit poster verified). claude-setup-personal: unarchive, rename -> claude-setup-private,
   copy server/ + client/ from claude-comms, README. Local folder
   ~/claude-setup-private; snapshot.env + send-client-configs default
   repointed; symlinks ~/claude-setup-personal and old phone path ->
   new folder. sudo-window.env REPO -> claude-setup-private (new audit
   issues there; old ones stay in claude-comms as history).
   Verify: a snapshot commit lands; audit poster runs clean.
4. DONE 21:46 CST (a1ff195). claude-comms: tree = README only (configs + heartbeat copy removed;
   history keeps them). repos.conf folder for comms: "-".
5. DONE 22:10 CST (check ok, alert opened + closed in public CI). Heartbeat (#46): owner-only guard in check-heartbeat.py (test);
   workflow no longer PUBLIC_EXCLUDE'd; install-heartbeat.sh with the
   public repo (labels, issue); heartbeat.env repointed; close old #59
   in claude-comms; dispatch check + alert test (limit 0).
   Docs: forks need scheduled workflows enabled (verify the GitHub doc).
6. DONE 22:15 CST (shipped 74dfea0). Docs: howto/two-repos.md -> three-repos.md; README Start here.

## Undo
Rename back, re-archive, restore configs from
~/.local/state/claude-setup/pre-rename-*/ backups.
