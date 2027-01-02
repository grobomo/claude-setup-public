# claude/gsu-run

Time-limited passwordless sudo for Claude, with a plan and an audit.
Decision: wiki/decisions/0013 (B + D, user-approved 2026-12-06).

## Parts
- `claude-sudo-window.sh`: the root program (`gsu`): grant, expire, status, install; runs the plan and writes the audit.
- `install-claude-sudo-window.sh`: installs it and its timer and cleanup units as root-owned copies; `undo` removes them.
- `swap-claude-sudo-window.sh`: root step of a gsu run (#3462): swaps the pinned new `claude-sudo-window` in by rename, keeps the old copy as `.old`.
- `gsu-path`: prints the root-owned path of one run part (new `gsu-run` name, else the old `sudo-window` one).
- `add-gsu-workers.sh`: lists the worker accounts for a run (installed as `claude-add-gsu-workers`).
- `check-sudo-plan-fresh.sh`: exit 1 if a staged plan already ran.
- `retire-ran-sudo-plans.sh`: moves plans that fully ran to `sudo-plans-done/`.
- `post-sudo-audits-to-github.sh`: posts each new audit as a closed issue in a private repo.
- `install-sudo-audit-github-record.sh`: installs the user path unit that runs the poster (the hourly retry is the clock user job claude-sudo-audit-post, #2571; the old timer is removed).
- `watch-gsu-runs.py`: reads run logs, queues failed runs, and moves covered cards.
- `install-watch-gsu-runs.sh`: removes the old timer (#2570).
- `unit-installers.list`: installers that write user units from a heredoc, read by `check-unit-drift.sh` and `tools/deploy-main`.
- `shell/`: root-owned shell snippets for the user's `gsu` commands and shortcuts (own README).
- `tests/`: the tests for this module, one per part.

How a window works:
1. Claude writes ~/.local/state/claude-setup/sudo-plan.md: why, files,
   and every command as a `$ sudo ...` line.
2. User runs `sudo claude-sudo-window grant` (default 5 min): reads
   the plan, types yes. A visudo-checked rule goes in
   /etc/sudoers.d/90-claude-sudo-window.
   v4: gsu can also run commands itself, right after your yes, on your
   screen (user request, claude-comms#7). Plan line types:
       $ sudo CMD
       $ gsu-run CMD
       $ gsu-run-private CMD
       $ gsu-ask CMD
       $ gsu-pause TEXT
       $ gsu-totp TEXT
   What each does:
   - `sudo CMD`: Claude runs it in the window (audited).
   - `gsu-run CMD`: gsu runs it as root; output shown + saved.
   - `gsu-run-private CMD`: same, output shown ONLY (secret keys).
   - `gsu-ask CMD`: like gsu-run, but CMD may ask you questions; you type the answers (only output is saved, v11, #107).
   - `gsu-pause TEXT`: show TEXT, wait for Enter ("copy it now").
   - `gsu-totp TEXT`: you type a code from your phone app; wrong or none stops the run (#1241, see "What the code prompt means" in modules/security/totp).
   In order; the first failure stops the rest and no window opens. A
   plan with only gsu-run lines opens no window at all. Reboots: use
   `shutdown -r +1` so the audit finishes first. The plan is read as
   you, cleaned of control codes, and that one copy is shown and run.
   v5: a plan runs once. Its hash is recorded at your "yes"; gsu
   refuses the same plan again (Claude writes a new one).
   v6 (#70, plan wiki/plans/gsu-v6.md):
       $ gsu-check CMD
       $ gsu-if-ok CMD
       $ gsu-if-fail CMD
       $ gsu-limit N
   - `gsu-check CMD`: run CMD; its result picks the lines.
   - `gsu-if-ok CMD`: run only if the check passed.
   - `gsu-if-fail CMD`: run only if it failed.
   - `gsu-limit N`: next step's time limit, N min (1-120; default 10, gsu-ask 5: #231).
   A failing check is not a failure. One level, no nesting. Over its
   limit a step is killed and the rest skipped (exit 4).
   v16 (#3815): `$ gsu-ask-check CMD` is a check that reads your
   terminal like gsu-ask, with echo off: a pasted login code reaches
   CMD but is never shown or saved to run.log. The approval queue
   uses it as the gate of a "# needs-input" card, and holds that card
   ("held until the gsu window script update") while the installed
   window script lacks this kind.
   Approval queue (#2216): a steps file may hold "# needs switch
   NAME=VALUE" (a-z, 0-9, -). Until `cutover get NAME` prints VALUE the
   card is held: left out of plan, count and the queue ask, one stderr
   line "#N held: switch NAME reads X, needs VALUE". A bad line or a
   failed read holds it too. It stays in Pending approval.
   v18 (#4779): on a terminal, grant runs inside a root-owned tmux
   session (socket in the log root). If your SSH link drops, the run
   keeps going. Run gsu again as the same user: it reattaches (before
   the plan-hash check, so no "plan already ran"). Another user is
   refused. Detach with Ctrl-b d; the run stays live. No terminal,
   no tmux, or GSU_NO_SESSION=1: the run stays in your session.
   RCA: wiki/rca/gsu-run-dies-with-ssh-session.md. Test:
   tests/test_gsu_session.sh.
   Watch: Claude's group can READ the run log live
   (/var/log/claude-sudo-window/<time>/run.log), never write it.
   Stop: Claude runs `touch ~/.local/state/claude-setup/gsu-stop`;
   gsu kills the running step, skips the rest, exit 5. Claude can
   only stop, never start or change a step. A stop file left from
   before is removed at your "yes".
   v7 (#77): plans stack. Besides sudo-plan.md, every
   ~/.local/state/claude-setup/sudo-plans/*.md is read (name order) and
   joined into the one copy shown: one "yes" runs them all, in order;
   the first failure stops the rest. Claude removes plans that ran.
   v8 (#8): `$ gsu-important TEXT` is not run. Its lines are shown
   in a "!! IMPORTANT" box before "Type yes" and again after the run
   (or when the window opens). Claude must add one to every plan
   that breaks something for you: what changes, why, what you do.
       $ gsu-important After gsu:
       $ gsu-important set VPN DNS
       $ gsu-important to 203.0.113.1
       $ gsu-important because the
       $ gsu-important todo and wiki
       $ gsu-important move there.
       $ gsu-important why: DNS moved
   v10 (#99): the audit names the command behind a change to
   /etc/group, gshadow, passwd or shadow ("changed (planned:
   groupadd)"). Only changes no planned command explains say
   CHANGED and raise the alert. sudoers/authorized_keys always
   alert; "sh -c ..." never explains. Tests: test_audit_explain.sh
   #2603: a step that ran systemd-sysusers (or a script that
   mentions it) also explains /etc/group and /etc/gshadow, but only
   if the window-start copy (before/) shows nothing removed and
   every added line is a "g NAME" group in /etc/sysusers.d. Test:
   tests/test_sudo_audit_sysusers_groups.sh
   v10 (#119): gsu-important is for awareness only ("IMPORTANT").
   Things you must do yourself go in `$ gsu-user-action TEXT`
   lines, one exact command each (not run): shown before "Type
   yes" ("AFTER THE RUN, YOU WILL DO") and after a run that
   worked ("YOUR TURN (do this now)"). The leftover "No window
   (none planned)" line is gone.
       $ gsu-user-action sudo -iu NAME
   v11 (#279): a sudoers.d file whose sha256 equals a plan
   `gsu-file` line (copy re-checked, a step used it) shows
   "changed (planned: gsu-file, sha OK)", no alert; any other
   change still alerts. The setuid scan lists files only.
   Test: test_audit_gsu_file.sh
   v14 (#464, audit G1): every line a step prints is saved to
   run.log with a "| " in front, so only gsu writes "== "
   markers (a printed fake header can no longer make an
   /etc/passwd change look planned). Test:
   test_gsu_output_prefix.sh
   #3781: a child that left its session (setsid) and still holds
   stdout cannot block the "== step N exit" line: the prefix filter
   gets 3 s after the step ends, then it is stopped. Test:
   tests/test_gsu_run_one_own_session.sh
   v15 (#558): on a terminal the plan opens in less, at the
   top, so you page down instead of scrolling up. The tip
   shows before it and as the less prompt:
       G=end space=page
       q=done then type yes
   After q, "Type yes:" is asked as before. Pipes and dumb
   terminals get plain text. less runs locked down (env -i,
   LESSSECURE=1, no history; man less, SECURITY:
   https://man7.org/linux/man-pages/man1/less.1.html).
   Test: test_gsu_pager.sh
   v9 (#106): a step never runs a file Claude can still edit. Pin it:
       $ gsu-file NAME SHA /abs/path
       $ gsu-run sh $GSU_FILES/NAME
   Before the plan is shown, gsu copies PATH (read as you, max
   10 MB) to a root-owned folder and refuses the plan if the hash
   differs. Steps run the copy. Steps also start in `/` with a clean
   env (PATH, HOME=/root, LANG, GSU_FILES only).
   Audit record (post-sudo-audits-to-github.sh v2): posts root's
   copy of audit.md and flags it if Claude's copy differs.
3. Expiry: transient timer removes the rule; at boot a cleanup unit
   removes any leftover.
4. Audit: sudo's journal lines vs the plan; files changed in /etc;
   passwd/shadow/sudoers/authorized_keys; new setuid files. Copy in
   ~/.local/state/claude-setup/sudo-audit-latest.md; anything
   unplanned -> ALERT-sudo-window (shown by the start hook).
   v17 (#4137, RCA 0059): a run with gsu-run steps only, or one where a step failed (exit 4) or Claude stopped it (exit 5), returns at once; its audit (about 60 s, mostly the setuid scan) runs in the background and holds the run lock until audit.md is written, and the box says "audit runs in the background; see audit.md". The next grant waits up to 120 s for that audit (marker `audit-running` in the log root) before it refuses "Another gsu run is in progress.". Test: tests/test_gsu_exit_not_wait_for_audit.sh.
Full logs: /var/log/claude-sudo-window/<time>/ (root-owned; v6:
Claude's group may read new ones; used-plans stays root only).

Workers (v13, #292, decision 0057, plan gsu-per-worker): root's
config may list worker accounts (`sudo claude-sudo-window install
PLANUSER WORKER...`). `claude-sudo-window grant ACCOUNT [MIN]` runs
that account's plan (ACCOUNT = PLANUSER or a listed worker; a number
is minutes, never an account). A worker plan may have gsu-run steps
only: `$ sudo` lines are refused, so no worker window or sudoers rule
exists. One `flock` lock = one run at a time. Run dir has an `account`
file; used-plans rows are `HASH TS ACCOUNT`; the log root is root 711 plus one ACL (`u:PLANUSER:rx`) so the manager can list runs, workers cannot
(only each run dir carries its account's group); a worker run is also
copied to PLANUSER's sudo-audits/TS-ACCOUNT.md (and its ALERT), with
an ACL on the run dir. Not yet (5b part 2): `pending` list, the gsu
shell wrapper taking an account, watcher/retire per account. Tests:
tests/test_gsu_per_worker.sh (no root, user namespace).

Listing the workers (#293 stage 2, #603): one gsu run does it all, no
hand-made root file. The queue step runs the fixed script
add-gsu-workers.sh (installed as /usr/local/sbin/claude-add-gsu-workers,
no arguments). With no config it derives the accounts from what root
already trusts: PLANUSER = the `PLANUSER=` already in gsu's conf (stage
1); workers = local accounts (uid >= 1000) named `claude<digits>`,
minus PLANUSER and the human. Only root creates accounts, so the
caller chooses nothing, and the repo holds a naming pattern, not
names. It then calls `claude-sudo-window install PLANUSER WORKER...`
with the human kept from the current gsu conf. Other naming scheme:
root may create /etc/claude-gsu-workers.conf (lines `PLANUSER=NAME`,
`WORKER=NAME`; comments with #; not group/other writable); if it
exists it wins. Test: tests/test_add_gsu_workers.sh.

Asking for gsu on GitHub (claude-comms#8, 2026-12-08): the ask
marker's first button means "done", so the user runs gsu, then taps
once: `<!-- ask: gsu done|wait|problem -->`. Not "ok, gsu now": that
needs a second typed "done" afterwards.

Claude's own account (#8, step 2): `sudo claude-sudo-window install
CLAUDE_USER` records it. Then gsu reads that user's plan, writes its
audit there, watches its stop file, and refuses `$ sudo` lines
(decision 0030: no window for Claude). Without it: one user, as before.

Install once (read claude-sudo-window.sh first):
    cd ~/claude-setup/modules/claude
    cd sudo-window
    sh install-claude-sudo-window.sh
Re-run it after updates; `... undo` removes everything.

Short commands (from shell/claude-sudo-window-commands.sh, root-owned
copy linked into ~/.bashrc.d; "gs" is Ghostscript, so gsu):
    gsu          grant 5 min
    gsu 15       grant 15 min
    gsu plan     read Claude's plan
    gsu status   is a window open
    gsu expire   close early
    gsu audit    read the last audit
`gsu expire` closes early (audit runs). `claude2` is sudo -iu claude2 (exit = back).
(The older gsu-plan, gsu-status, gsu-close, gsu-audit still work.)
Your other shortcuts (#177): shell/user-shortcuts.sh, installed
as a root-owned copy next to commands.sh, which sources it.
    cmds         list them all
    claude2      = sudo -iu claude2
Every command Claude asks you to run gets a "#: NAME TEXT" line
there (test_gsu_commands.sh checks each function has one).

GitHub record (optional, no root): one closed issue per window
(label sudo-window): plan as granted + audit as the closing comment.
Run `sh install-sudo-audit-github-record.sh OWNER/REPO`; OWNER/REPO must be a PRIVATE repo.
A user path unit posts each new audit from
~/.local/state/claude-setup/sudo-audits/ (post-sudo-audits-to-github.sh).
Before posting, the same unit runs retire-ran-sudo-plans.sh (#107):
a plan in sudo-plans/ whose every gsu step exited 0 in one run newer
than the plan moves to sudo-plans-done/, so the next "yes" does not
run it again. Test: tests/test_retire_ran_sudo_plans.sh.

check-sudo-plan-fresh.sh (#1323) runs before any "run gsu" ask
(tools/approval-queue): exit 1 if the staged text (joined as gsu
joins it) equals a past window's plan.md, which gsu would refuse
("This plan already ran"). No root. Test:
tests/test_check_sudo_plan_fresh.sh.

Integrate (files are the interface; any tool can use them):
- plan in:   ~/.local/state/claude-setup/sudo-plan.md
  (`$ sudo CMD ARGS` lines = the allowed list)
- open?:     /run/claude-sudo-window exists (TS, START, END, USER)
- audit out: ~/.local/state/claude-setup/sudo-audit-latest.md
  and sudo-audits/<TS>.md (one per window, ends with the plan)
- alert out: ~/.local/state/claude-setup/ALERT-sudo-window
- CLI:       claude-sudo-window grant|expire|status|install
- journal:   journalctl -t claude-sudo-window

Limits: you type your sudo password into gsu. Claude now runs as its
own Unix user (done 2026-12-09, see
wiki/plans/claude-user-migration.md), so it cannot edit your ~/.bashrc
to fake gsu.
During a window Claude is root, so it COULD tamper with the
audit. The audit catches mistakes and honest drift, not a hostile
root. Independent records: auditd `rootcmd` rules (hardening/logging),
and later off-box forwarding (decision 0015).
Test: tests/test_claude_sudo_window.sh, CI only (makes a user, needs
root + systemd). CSW_PART=window|steps|more runs one part; CI runs
the three in parallel once the workflow has the part axis (#346).

## Failed runs reach Claude at once (#97)
`watch-gsu-runs.py` reads the run logs every 15 min (a clock user
job, `modules/clock/user-jobs.d/claude-watch-gsu-runs`, decision 0196;
no root) and queues a failed run as a secretary item: a run step
that exits non-zero, or a STOPPED run (a failed gsu-check or
gsu-ask-check is a normal gate, #3815). Claude then writes a fix plan and asks you for a
new yes. It never runs anything itself.

Runs that end without a step result count as failed too (#231):
a step killed or cancelled mid-way (its `Script done` line has a
non-zero code and no `== step N exit` follows), or a run with no
audit whose log has not changed for 5 min (`GSU_STALE_SECS`) while
no gsu process runs (a gsu-ask may wait on you longer). gsu-ask runs
`script -q`, so new logs have no `Script done` line; a run whose last
step shows the typed-input prompt and has no result is named "run
stopped after the typed-input prompt" (#3858).

    sh install-watch-gsu-runs.sh

It removes the old timer and installs nothing.
Check: `bash tests/test_clock_job_claude_watch_gsu_runs.sh`.
The item names every plan title and #N in a stacked plan.md.
Test: tests/test_watch_gsu_runs.sh (fake logs + fake secretary).

## Covers: cards a gsu plan applies (#703)
A plan names the cards it applies on a line of its own:

    Covers: #41 #42

After the run, `watch-gsu-runs.py` handles each covered card:
- every step passed: the card moves to Queued (back to its
  worker) with one note;
- a step failed, or the run stopped at a check: one comment,
  the card stays in Pending approval;
- no Covers line: nothing happens.

It never withdraws an open ask; a note refused for one is
skipped (#541) and the card still moves. A "Needs gsu plan:
SHA" card is covered the same way: put its number in Covers.
`BOARD_CMD` (default tools/board; empty = no moves) is the
board command.

`tools/deploy-main` feeds this: if a commit subject of the
root-installed files names #N, it comments on card N (with the
file list and the Covers hint) instead of opening a "Needs gsu
plan" twin card. No #N in any subject: the old card.
Tests: tests/test_watch_gsu_runs.sh (V1-V6) and
tests/test_deploy_main.sh.

A run still in progress (no audit.md, log changed in the last 6 h)
shows at session start in show-session-facts.sh, so a new session
follows it: `tail -f <run>/run.log`.

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane.
