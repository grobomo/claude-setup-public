# claude-setup

Turn a fresh Linux server into a safe, repeatable home for Claude Code: hardened, backed up,
and able to work while you are away. Built and run entirely from a phone.

**Status: work in progress.** Public copy of a private working repo: every
change is scanned for secrets and personal data before it is published here.

## Why

- **Repeatable:** if the server dies, a new one can be set up the same way, and Claude's
  "essence" (configs, memory, history) restored.
- **Safe:** key-only SSH, least privilege, every third-party component reviewed and pinned.
- **Phone-first:** every instruction fits a 38-character screen; every command to copy is a
  short complete line.
- **Shareable:** everything is sanitized so modules can be published for others.

## Layout

```
modules/
  system/        base OS
  hardening/     make it safe
  claude/        Claude Code
  integrations/  outside services
  backup/        backup + restore
  monitoring/    alerts to your phone
tools/         run-local-tests, board,
               secretary, scanners
wiki/          knowledge base
```

Your own configs never go in this repo: they go to a private repo of
your own (see "Start here").

Each module has its own README with first-time steps, tests, and how to undo it.
Full plan: [wiki/plans/modules.md](wiki/plans/modules.md).

## Modules

- `hardening/ssh`: **built**. Device + backup keys; key-only login with auto-rollback trial.
  Published as [ssh-key-login-setup](https://github.com/USER/ssh-key-login-setup).
- `hardening/selinux`: **built**. SELinux disabled -> permissive -> enforcing; enforcing
  starts as a trial that rolls back by itself unless confirmed.
- `backup/config-snapshot`: **built**. Daily snapshot of your Claude configs (server and
  phone/laptop) to YOUR private repo.
- `monitoring/heartbeat`: **built**. Dead man's switch: the server updates an issue every
  15 min; free CI in your public fork alerts you when it stops.
- `monitoring/ssh-login-alert`: **built**. Every SSH login -> a comment on an issue in
  your PRIVATE repo (phone push needs a separate posting account).
- `monitoring/vpn-login-alert`: **built**. A WireGuard peer connects (first time, or after 1 h away) -> a comment
  on the same kind of issue, within about a minute.
- `monitoring/security-digest`: **built**. Daily summary (logins, failed attempts, sudo)
  to your PRIVATE repo: an off-server copy of what matters.
- `monitoring/repo-fingerprints`: **built**. Daily check that
  old repos did not change (hash of branch and tag commits, no
  clone). A change opens a P1 card to investigate (#205).
- `monitoring/scheduled-jobs`: **built**. Lists every
  systemd timer (last/next run, result), failed first; the
  todo app's Schedule page shows it (#193).
- `claude/lock`: **built**, still in `tools/`. One Claude at a time.
- `claude/research`: **built**, still in `tools/`. Reddit reader wrapper.
- `remote-workers`: **built, not installed** (#337). Forced-command control script for workers on a second server (plan: wiki/plans/vps2-workers.md).
- `claude/p0-all-hands`: **built** (#381). One P0 button in the todo app: every worker drops its card and works on the P0 card until it ends. Replaces Focus (#282). How to: [wiki/howto/use-p0-all-hands.md](wiki/howto/use-p0-all-hands.md). Open: #456 (P0 labels missing).
- `claude/hide-pr-attribution`: **built** (#538). Hides the PR "Generated with Claude Code" line for one Claude user; first-time steps in its README.
- Everything else: planned, see the project board (`tools/board list`).

## How we work

- Plan first (`wiki/plans/`), record decisions (`wiki/decisions/`), then build one step at
  a time.
- Tests that touch the real thing (real sshd, real GitHub), proven by breaking the code on
  purpose; CI on several Linux systems.
- Every server change is logged in the private repo: `wiki/server-changelog.md` (private wiki, decision 0032).
- Lessons learned: [wiki/lessons.md](wiki/lessons.md).

## Start here

New to this? On your server, as your normal user:

1. Fork this repo; clone your fork to `~/claude-setup`.
2. Create two PRIVATE repos: one for configs and sudo audits, one for
   talking with Claude, e.g.
   `gh repo create claude-setup-private --private --add-readme` and
   `gh repo create claude-comms --private --add-readme`.
3. Run the installers you want, each module's README first; e.g.
   `sh modules/backup/config-snapshot/install-config-snapshot.sh OWNER/claude-setup-private`.
4. Put your private values (deny-list, repo names) in
   `~/.config/claude-setup/`, never in the repo.

How the three repos fit together (setup public, setup private, comms):
[wiki/howto/three-repos.md](wiki/howto/three-repos.md).
Knowledge base index: [wiki/README.md](wiki/README.md).
