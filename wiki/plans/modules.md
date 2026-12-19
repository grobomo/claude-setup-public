# Plan: module layout
<!-- Index: Module layout (draft) -->

Status: building: restic (backup) left; layout agreed 2026-12-06. Built: hardening/firewall (#1113), system, hardening/ssh, claude/lock, research, config-snapshot (modules/ dirs).

## Goal

Organize claude-setup into modules a stranger can follow, and that we can find again later.
Two levels: **areas** (top level) contain **modules**. Each module is one publishable unit.

```
modules/
  system/        base OS
    packages/
    updates/
    users-sudo/
  hardening/     make it safe
    ssh/
    firewall/
    openscap/
  claude/        Claude Code
    install/
    config/
    lock/
    research/
  integrations/  outside services
    github/
  backup/        backup + restore
    config-snapshot/
    restic/
```

Named by purpose (user, 2026-12-06): "server" did not separate anything (backup and
GitHub also run on the server), and "automation" was confusing because the whole repo
automates setup.

## Areas

**system/** -- makes the box usable.
- `packages`: git, podman, tmux, man pages, gh (decisions 0002, 0003, 0010).
- `updates`: apply updates; automatic security updates (to decide).
- `users-sudo`: normal user, sudo group, sudo rules.

**hardening/** -- makes it safe.
- `ssh`: all SSH, client and server side (user, 2026-12-06):
  - keys: device key + password-manager backup key (built).
  - key-only login with auto-rollback trial (built). Root login off lives here.
  - sshd hardening: GSSAPI/Kerberos off, MaxAuthTries, keepalive, AllowUsers,
    algorithms (decision 0008 extras, plus new: algorithms). Needs research and a decision.
  - client keepalive (`~/.ssh/config`), disconnects and tmux how-to.
- `firewall`: allow only what is needed (SSH). Tool (firewalld, others) to research.
- `openscap`: OpenSCAP CIS scan and chosen fixes (decision 0009).

**claude/** -- Claude Code and how it is set up.
- `install`: verified install and version pin (Claude Code is unverified in the inventory).
- `config`: global CLAUDE.md, settings, skills, memory (sanitized templates).
- `lock`: one Claude at a time (`modules/claude/lock/`: `cl`, `claude-unattended`, aliases installer; old `tools/` paths are wrappers). Built 2026-12-07 (#42).
- `research`: `modules/claude/research/` (Reddit wrapper + skill installer, built 2026-12-07, #43); polite web reader (planned).

**integrations/** -- outside services Claude works with (user, 2026-12-06).
- `github`: account and scopes (0010), issue trigger, timer sweep, self-hosted runner,
  `[claude]` marker and loop brake (0011), heartbeat issue, dead man's switch (0001).
- Reddit stays in `claude/research`: a research tool, not an integration (user, 2026-12-06).

**backup/** -- disaster recovery (plan: backup-and-recovery.md, decision 0006).
- `config-snapshot`: daily snapshot of Claude configs to the private repo (built and
  running 2026-12-06; user: "don't wait for the second provider").
- `restic`: encrypted backups, off-site copy, restore drill.
- Its own area: it covers system, Claude state, and personal configs, and holds everything.

## Personal configs (user, 2026-12-06: "all of my personal configs should be preserved")

Found 2026-12-06: the only personal file in the home folder is `~/.bashrc`, and it **replaced**
the distro default (`/etc/skel/.bashrc`) instead of extending it. That dropped the default's
`PATH` block (why `claude` was "not found" and the user added `PATH="$PATH:~/.local/bin"`),
`/etc/bashrc` loading, and `~/.bashrc.d/` loading. `.bash_profile` and `.bash_logout` are
unchanged defaults.

Done 2026-12-06 (user approved; `p`/`pp` now point to `personal.sh`):
- `~/.bashrc`: back to the distro default; scripts never edit it.
- `~/.bashrc.d/personal.sh`: the user's aliases (`p`, `pp`, `cd ~/claude-setup`).
- `~/.bashrc.d/claude-setup.sh`: `cl`, `claude` (installed by the `claude/lock` module).
- 2026-12-07: user data moved OUT of this repo to a separate private repo
  (claude-setup-personal: server/, client/), because this repo will be published (#64, #48).
- User data lives in the private repo under `personal/` (never published), installed by a
  small `personal` restore step. Secrets never in git (gh token, Claude login): log in again,
  or restore from the encrypted backup. Claude memory and chats: backup, not git.
- Claude settings: `~/.claude/settings.json` copied to `personal/server/claude/` (2026-12-06).
  Holds the user's classic display (`"tui": "default"`, makes swipe-scrolling work on a
  phone), theme, and permission mode. The `claude/config` module will install it on a new
  server. A copy, not a symlink: Claude Code rewrites the file when settings change.
- A check script lists home-folder files that differ from `/etc/skel` and are not captured.
  It also compares `~/.claude/settings.json` with the saved copy.
- Client configs (the device you connect from, e.g. iSH on a phone): user wants them
  captured, kept separate from server configs: `personal/client/` vs `personal/server/`.
  Needs a small capture script run on the client (to plan).

## Module conventions

Every module folder has:
- `README.md`: what it does, why, first-time steps (phone-sized commands), how to undo.
- Scripts named verb-first (`enable-ssh-key-only-login.sh`), self-contained (no shared
  library, so each works when downloaded alone).
- Scripts that change the system: preflight checks, show plan + ask `yes`, `status`, `undo`,
  and a short result block to paste back.
- `tests/`: real tests in containers/CI, plus deliberate breaks to prove them.
- `docs/` (optional): how-tos specific to the module.
- Sanitized always: a module is published by copying its folder + a PII scan.

Stays outside modules (project-wide): `wiki/` (decisions, plans, change log, lessons,
inventory), CI workflows at the repo root, this plan.

## Public vs private

- **Private repo** `USER/claude-setup`: everything (created 2026-12-06).
- **Public repos**: one per published module, copied from its folder after review.
  Today: `hardening/ssh` -> `USER/ssh-key-login-setup`.
- Nothing becomes public without an explicit user OK on the list of changes.

## Steps (one at a time, user reviews between)

1. User reviews this layout.
2. Move `modules/ssh-key-login` -> `modules/hardening/ssh`; finish shellcheck on its tests.
3. SSH hardening research (Reddit + GitHub per rule 7) -> decision record -> build + test.
4. Move `tools/` into `claude/lock` and `claude/research` (update the `cl` alias with it).
   With it: `.bashrc` -> default + `~/.bashrc.d/` files (user approval first).
5. Wiki review: stale pages, duplicates, ideas still marked open; group lessons and
   how-tos by pattern (see below).
6. git on the server (phase 1, needs user sudo), then normal commits and PRs.

## Wiki review: what to look for (step 5)

- Pages superseded by later work (e.g. decision 0008's file name vs the built script).
- Lessons that repeat a pattern -> a short "principles" page with links:
  test the real thing; logs before code; phone-first output; verify before trust.
- How-tos that belong to a module -> move into that module's `docs/`.
- User-specific details to keep out of anything that will be public.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. Layout, moves and the modules that exist: system, hardening/ssh, claude/lock, research, config-snapshot (built: #42, #43).
2. (built: #1113) `modules/hardening/firewall`: decision record (tool choice: firewalld, with the sources), then the module with README, preflight, plan and `yes`, `status` and `undo` as the module conventions say, and container tests with a deliberate break. Applying it on this server needs sudo and is not part of this phase.

Not in the list: `backup/restic` (the user's choices are pending and it has its own plan, [backup-and-recovery](backup-and-recovery.md)) and anything that applies a module here with sudo.
