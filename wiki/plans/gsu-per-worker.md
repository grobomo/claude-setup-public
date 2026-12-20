# gsu per worker: design (step 5a)
<!-- Index: gsu per worker: design (#291) || design (step 5a), install steps (5c, #293) -->

Card #291. Status: building: 5b part 2 (`pending` list, `gsu ACCOUNT`) and 5c install by the user left; design 5a and 5b part 1 (code, #292) and the install-plan writer (#293) built 2026-12-14. Parent plan: [workers-do-all-work.md](workers-do-all-work.md) (#275), step 5. Decision: [0057](../decisions/0057-gsu-per-worker.md). Code and tests are card 5b; install is 5c.

## Goal

A worker (claude2, claude3, claude4 ...) writes a gsu plan in its own home. The user runs `gsu`, reads that worker's plan, types yes, and root runs the steps. The same guards as today: the user's yes on a plan they read, one copy shown and run, a per-run audit that compares what ran with the plan. A worker's run never touches another account.

## What is single-user today

In `claude-sudo-window.sh` (v12):

- `user_of` (lines 110-112) returns one name: `PLANUSER=` or else `USER=` from `/etc/claude-sudo-window.conf`.
- `grant` reads that one user's plan (387), stop file (455), group (460) and audit copy (`audit()`, 336-349).
- `SUDOERS` (71) is one fixed path. `OPEN`, `MARK` and the expiry timer are one window.
- `used-plans` (412) is keyed on the plan hash only.
- There is no lock. The only guard is "sudoers file exists" (386), and a gsu-run-only plan never creates it, so two `gsu` runs in two terminals can overlap.

## Design

### 1. Accounts come from root's config only

`/etc/claude-sudo-window.conf` gets one line: `WORKERS=claude2 claude3 claude4` (space separated). Written by `install` (root, from the user's terminal, as `PLANUSER` is today). The set of accounts gsu serves is `PLANUSER` plus `WORKERS`. Each name is checked against `[a-z_][a-z0-9_-]{0,31}` and must exist, must not be root or the human user. Nothing a caller or a plan says can add an account.

### 2. Which account: an argument, default unchanged

- `gsu-tool grant [MIN]` is unchanged: it serves `PLANUSER`.
- `grant ACCOUNT [MIN]`: ACCOUNT must be in the config list, else "unknown account", exit 1. A number is never a valid account name, so the two forms cannot be confused.

`grant` sets `U=ACCOUNT` once at the top. Everything that used `user_of` for "whose plan" uses `U`. `user_of` stays for the default.

### 3. Per-account paths

Derived from `getent passwd ACCOUNT`, never from the environment:

- plan: `$H/.local/state/claude-setup/sudo-plan.md` and `sudo-plans/*.md` (same file layout as today, in the worker's own home).
- stop file: the worker's `gsu-stop`. A worker can stop only its own run.
- run dir: `/var/log/claude-sudo-window/<ts>/`, as now. New root-written file `<ts>/account` holds the name. The audit and the watchers read the account from there, not from the run's plan text.
- group: the run dir is `root:ACCOUNT-group 750`, so the worker reads its own live `run.log` and no other worker's.
- log root: today (460) `grant` does `chgrp USER-group` and `chmod 750` on `/var/log/claude-sudo-window` itself. With several accounts that breaks: a worker outside that group cannot even enter the folder to reach its own run dir, and each run would re-chgrp it to the last account. So the log root becomes `root:root 711` (enter, no listing) and only run dirs carry the account group. A worker can enter but cannot list, and cannot open another worker's `750` run dir. Lines 366 and 460 change; for the legacy single user nothing is lost, since the run dir is still readable by that user's group.

### 4. No sudoers rule for workers

Decision 0030 already says a plan for the Claude account may not hold `$ sudo` lines (line 399 refuses them when `PLANUSER` is set). Workers get the same rule: for every listed account, `$ sudo` lines are refused. So the only grant that exists for workers is "run these steps as root", which opens no window and writes no sudoers file.

Deviation from the card text ("per-user sudoers file"): a per-user sudoers file would hold nothing, so the design has none. `SUDOERS` stays for the legacy case (no `PLANUSER` set, one human user). This also makes "a worker's window never grants another account" true by construction: there is no worker window, and no rule names any account but the legacy user. Test in 5b: a worker plan with a `$ sudo` line is refused, and no file appears in `/etc/sudoers.d`.

### 5. One lock: one run at a time

At the top of `grant`: `exec 9>"$LOGROOT/lock"; flock -n 9 || fail "Another gsu run is in progress"`. Held for the whole grant: plan shown, yes, steps, audit. Reasons:

- Two plans (two workers) cannot run side by side, which keeps the audit honest (it compares one plan with the journal of one time span) and the screen readable.
- It also closes the existing gap above (two gsu-run-only runs overlapping).
- `flock` is util-linux, `/bin/flock` on this server. The lock dies with the process, so a crash leaves no stale lock.

Gotcha for 5b: child steps inherit fd 9, so a step that leaves a background process would hold the lock after the run. `run_one` starts steps with `9>&-`. Test: a step that backgrounds `sleep` does not block the next `grant`.

The window case (legacy `$ sudo`) keeps `OPEN` as its guard for "a window is open"; the lock covers only the run itself.

While the user reads one plan, the others wait. That is intended: the user answers one at a time. `gsu` with no account (see 7) shows the queue first.

### 6. Used-plans and audit per run

- `used-plans` line becomes `HASH TS ACCOUNT`. The check refuses a hash seen for the same account, and any old row without an account (back-compat). Two workers with byte-identical plans each run once.
- The audit already writes one folder per run with `plan.md`, `planned.txt`, `run.log`, `audit.md`. New: header `account: NAME`; the sudo-journal grep, the `authorized_keys` check and the ALERT file use the run's account, not the global user.
- Copies of the audit: the worker's own `sudo-audits/<ts>.md` and `sudo-audit-latest.md` (as now, written as that user), plus the manager account's `sudo-audits/<ts>-ACCOUNT.md`. The second copy is how L4 "reads every audit" (decision 0052) and how `post-sudo-audits-to-github.sh` posts worker runs with no code change beyond the name. An ALERT file is written for both the worker and the manager account.
- The poster compares the user copy with root's `audit.md`. The manager account must be able to read worker run dirs for that: grant it with one ACL per run dir, `setfacl -m u:MANAGER:rX` (`setfacl` is `/bin/setfacl` here). Not a shared group: a shared group would let each worker read the others' plans. If the ACL is missing the poster already falls back to the user copy with a note.
- `watch-gsu-runs.py` reads every run dir under the log root, so a failed worker run reaches the secretary as a failed run. Its message gets the account name from `<ts>/account`.
- `retire-ran-sudo-plans.sh` matches a plan to a run by file time only. With several accounts it must only look at runs whose `account` equals the plan's owner (each worker runs it against its own `STATE_DIR`). 5b adds that check and a test.

### 7. `gsu` lists pending plans

The shell wrapper (`shell/claude-sudo-window-commands.sh`) runs as the user, who cannot read the workers' homes (mode 700 assumed). So listing is done by root, in the tool: new command `claude-sudo-window pending`. For each configured account it reads the plan as that account (`runuser`, as in `grant`) and prints `ACCOUNT  N lines  first-title  age`, nothing else. No plan text beyond a clean ASCII title (first line, 60 chars).

`gsu` with no argument and one pending account: runs it (as today). With several: prints the list and asks for the name. `gsu claude3` runs that one. `gsu 15` stays "15 minutes" (numbers only), `gsu plan ACCOUNT` and `gsu audit ACCOUNT` read the plan or the latest audit through root, since the user cannot read the worker's home.

Sketch of the output (38 columns):

```
Pending gsu plans:
  claude   3 steps   "Fix cron"    2m
  claude3  1 step    "Open port"   9m
Run one: gsu claude3
```

### 8. Install and rollout (5c)

Both the tool and the shell wrapper are root-owned installs and protected paths. 5c is a gsu plan the user taps, and the user reviews that PR. Order: install the new tool with `WORKERS=` empty (behaviour identical to v12), run the old tests, then set `WORKERS=` and run one harmless worker plan.

## Threat check

- A worker writes a plan naming another account's files? Plans run as root either way; the guard is still the user's yes on the full text. The audit names the worker, and the run is the worker's own `used-plans` row.
- A worker symlinks its plan to a secret? The plan is read with `runuser` as that worker, so it can only show what it can read already.
- A worker writes into `/var/log/claude-sudo-window`? The folder is root-owned; workers get read of their own run dir only (`750`, root-owned files).
- A worker's plan names a different account in its text? No effect: the account is the argument, validated against root's config.
- A worker triggers `grant`? It has no sudo for it. The user types `gsu`; the lock and the yes are the only way in.
- A worker stops another's run? The stop file path comes from the run's account home.

## Tests for 5b

Added to `tests/test_claude_sudo_window.sh` (CI only: makes users, needs root) and `tests/test_gsu_commands.sh`:

1. `grant claude3` reads claude3's plan, not claude's.
2. An account not in `WORKERS=` is refused; a number is not an account.
3. A `$ sudo` line in a worker plan is refused; `/etc/sudoers.d` unchanged.
4. Second `grant` while the first waits for yes: "in progress".
5. A step that backgrounds a process does not hold the lock.
6. Same plan text: claude2 then claude3 both run; claude2 again is refused.
7. `audit.md` and the user copy name the account; ALERT lands in the worker and manager homes.
8. `pending` lists two accounts and prints no plan text but the title; an unreadable plan prints "unreadable", not an error.
9. A worker can read its own run dir and `run.log`, cannot list the log root, and cannot read another worker's run dir. After runs for two accounts, the log root is still `root:root 711`.

Mutation checks in 5b: drop the `flock` line (test 4 must fail), drop the account check (test 2), drop `9>&-` (test 5), drop the `$ sudo` refusal for workers (test 3), set the log root back to `750` group-owned (test 9).

## Open points for the user

- Is the "workers see only their own run" rule (ACL, not a shared group) worth the `setfacl` dependency? The alternative is one shared group, simpler but workers read each other's plans.
- `gsu` with several pending plans asks which one. The user could instead want them run in time order. The design asks, because a plan runs as root.

## Not in this design

Running two plans in one yes (stacking across accounts): no, one account per run. A worker asking for `$ sudo`: no (0030).

## 5c: install steps (#293)

Tool: `tools/write-gsu-install-plan` prints a gsu plan that installs the three root-owned files (tool, `commands.sh`, `user-shortcuts.sh`) from a merged checkout, each pinned by `gsu-file` sha256, then checks them with `cmp`. It refuses a module folder with local changes and a HEAD that is not on origin/main (the module is a protected path, so merged means the user reviewed it). Test: `tests/test_write_gsu_install_plan.sh` runs the plan lines unchanged as fake root in a private mount.

Why not `install-claude-sudo-window.sh` or `claude-sudo-window install`: `install` needs `SUDO_USER` (who typed sudo), and gsu steps run in a clean env. Why `install` and never `cp`: gsu runs the plan from inside the old tool; `cp` would rewrite the running script (lesson 320).

Stage 1, after 5b (PR for #292) is merged. Before v13 only PLANUSER's plans are read, so the PLANUSER account (the manager) writes it, from its up-to-date main checkout:

```
git pull --ff-only
S=~/.local/state/claude-setup
P=$S/sudo-plans/50-gsu-update.md
tools/write-gsu-install-plan > $P
```

The user runs `gsu` and types yes. Expected: the last step prints the new `VER=`; the audit shows no change in /etc and no alert. `WORKERS=` is still empty, so gsu behaves as before; the next run sets the log root to `root:root 711`.

Stage 2, the user types it (it needs `SUDO_USER`). PLANUSER is the name in `/etc/claude-sudo-window.conf`:

```
G=claude-sudo-window
W="claude2 claude3 claude4"
sudo $G install PLANUSER $W
```

Then one harmless worker run: the worker writes its own plan (`# Test run`, a `Why:` line, `$ gsu-run id -un`); the user runs `sudo $G grant claude2` (`gsu claude2` once 5b part 2 lands). Check: run.log says `claude2`, `audit.md` has `account: claude2`, and a copy is in the manager's `sudo-audits/`.

Undo: stage 2, run `sudo $G install PLANUSER` (no workers). Stage 1, a plan from this tool on the previous commit (`git worktree add` at that commit).
