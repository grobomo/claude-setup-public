# Lessons: Claude setup training manual

How lessons change (user asked on #69, 2026-12-08): unlike decision
records, a lesson may be corrected, but only by adding a dated
"Update" line (never a silent rewrite). A lesson that no longer
applies moves to [lessons-archive.md](lessons-archive.md) with one
line saying when and why; its number is never reused, so links and
topic pages still find it.

**New lessons (since #318) are one file each in [lessons/](lessons/README.md). Do not append here.**

## Lesson 1: Where Claude Code keeps instructions and memory
Source: https://code.claude.com/docs/en/memory (checked 2026-12-05, Claude Code 2.1.337)

| What | Location | Scope | Who writes it |
|---|---|---|---|
| User instructions (global) | `~/.claude/CLAUDE.md` | Every project for this user | You |
| Project instructions | `<project>/CLAUDE.md` | That project. Can be committed to git and shared. | You |
| Auto memory | `~/.claude/projects/<project>/memory/MEMORY.md` + topic files | One project, this machine only | Claude |

Key points:
- `CLAUDE.md` files in the working directory and every directory above it load when Claude starts.
- Auto memory is keyed to the git repo, or to the project root when there's no repo. A rule saved while Claude runs in `$HOME` does **not** apply when it runs in `$HOME/claude-setup`.
- `MEMORY.md` is an index (one line per memory). It loads at the start of every session; the topic files get read when they're needed.
- Use `/memory` inside a session to see which memory files are loaded.

**Gotcha:** "Global" rules saved in auto memory aren't actually global. Put rules that should apply everywhere in `~/.claude/CLAUDE.md`.

**For the setup script:** copying `~/.claude/CLAUDE.md` to a new server carries your personal rules with you. Auto memory doesn't transfer between machines (docs: "Files are not shared across machines").

## Lesson 2: Identify the OS before following any guide
- `cat /etc/os-release` gives the distro, version, and `ID_LIKE` (its family). Here `ID_LIKE="rhel centos fedora"` is the evidence that RHEL docs apply.
- `id` shows your user and groups. Membership in `wheel` usually means sudo access on RHEL-family systems.

## Lesson 3: Measure memory before running two Claudes on a small server
Measured 2026-12-06 on the reference server (451 MB RAM, 512 MB swap), sampling every 0.5 s:
- Interactive Claude Code session: about 312-326 MB resident.
- Headless worker (`claude -p "Reply with exactly: OK"`): peak 229 MB, for a trivial 7 s task.
- Together: about 555 MB, more than total RAM. Swap use rose from 122 to 256 MB; lowest available
  memory 92 MB. No out-of-memory kill, but only with a trivial task.
- Conclusion: one Claude at a time (flock lock), plus a memory cap on unattended runs.

How to test safely: cap the test process so the kernel kills it, not your session:
`systemd-run --user --scope -p MemoryMax=350M -p MemorySwapMax=250M <command>`
(needs `memory` in `/sys/fs/cgroup/user.slice/user-$UID.slice/user@$UID.service/cgroup.controllers`).

**Gotcha:** `claude -p` waits 3 s for piped input when none is given. In scripts, add `< /dev/null`.

## Lesson 4: A test that passes for the wrong reason is worse than no test
Found 2026-12-06 in CI for `client-ssh-key-setup`:
- The test looked for the script at the wrong path. 10 checks failed (good), but 2 **passed**:
  "usage error exits with code 2" passed because the shell also exits 2 when the file is
  missing; "result has no private key" passed because there was no result at all.
- Fixes: stop with a loud error if the thing under test is missing; check the output too,
  not only the exit code; check that what you search for exists before checking what it lacks.
- It also only showed up in CI: on this server the paths happened to match. Test in the
  layout people will actually use (the public repo), not only your own.

## Lesson 5: Commands for a phone must fit one screen line
Found 2026-12-06: copying a long command on a phone splits it where the screen wrapped it,
and the shell runs each piece as a separate (broken) command.
- Make every line a complete command of at most 38 characters.
- Shorten long URLs and hashes with variables: `R=host`, `P=path`, then `curl https://$R/$P`.
  A long hash can be built in two halves: `S=first32`, then `S=${S}last32`.
- Backslash line continuations are not a fix: a pasted trailing space or a split mid-word
  still breaks them.

## Lesson 6: Test the real thing, on the systems people actually use
From building `enable-ssh-key-only-login.sh` (2026-12-06). CI with a real sshd found 4 things
no amount of reading would have:
- RHEL/Fedora also offer `gssapi` (Kerberos) login. "Only publickey" was the wrong test;
  "no password methods" is the real requirement.
- OpenSSH 10.6 prints `sshd -T` settings in MixedCase (`PermitRootLogin no`); older versions
  print lowercase. Compare case-insensitively.
- A timer test with an 8-second trial raced slow containers. Give timing tests slack.
- `sudo -E` is refused on Ubuntu runners; pass the one variable you need (`sudo CI=true ...`).
Also, mine: I pushed a test without running `bash -n` and a comment swallowed `; }`.
Always syntax-check before pushing, even a one-line change.

## Lesson 7: Old aliases can silently bypass a new setup
Found 2026-12-06: the client script installed and tested the new key fine, but the user's
everyday reconnect used a shell alias with a different key hard-coded (`-i old-key`). The
server did not know that key, so ssh fell back to asking for the password.
- Scripts do not see your aliases (aliases apply to interactive shells only), so the script's
  own test passed while the everyday command failed.
- Debug by comparing the two commands exactly: `alias`, `type ssh`, `~/.ssh/config`, and
  `ssh -v` (look for "Offering public key" and "Authentication succeeded (publickey)").
- Server side: `journalctl -u sshd | grep Accepted` shows which method each login used.

## Lesson 8: A safety net is only proven when it actually catches someone
2026-12-06: the user's first real run of the key-only script. The 10-minute rollback timer fired
on time and restored password login (seen in the journal), the first real-world proof beyond CI.
- The user expected 3 minutes but had run it without `apply 3` (the sudo log in the journal
  records the exact command). Check logs for what actually ran before debugging the code.
- Durations confuse; clock times do not. Show "undoes itself at 07:46", not "in 10 minutes".
- Test the real setting, not the message: CI now reads the timer's configured length
  (`OnActiveUSec` for systemd, the `sleep` argument otherwise).
- systemd gotcha: a relative timer (`--on-active`) has an empty `NextElapseUSecRealtime`.

## Lesson 9: Let the evidence confirm, and timers are not exact by default
2026-12-06, v6 of the key-only script:
- The user's idea: the proof that key login works IS the key login. The trial now reads the
  login log and keeps the change if it sees one, so "confirm" is no longer a required step.
- Trust only unforgeable log fields. Any user can write "Accepted publickey ..." with
  `logger`, even with the tag `sshd-session`; the journal's `_COMM` field is set by journald
  itself, so filter on it. Tested: a forged line is ignored; removing the filter fails CI.
- systemd timers default to `AccuracySec=1min`: a 30-second timer can fire up to a minute
  late (seen in CI, and 11 s late on this server). Set `--timer-property=AccuracySec=1s`.
- Diagnose, don't guess: printing the journal on failure showed the logic was right and the
  timer simply had not fired yet.

## Lesson 10: A "check-only" tool broke the thing it checked
2026-12-06: `systemd-analyze --user verify` (only meant to validate unit files) creates its own
`systemd/private` socket in `$XDG_RUNTIME_DIR`. Run for real, it replaced the user manager's
socket; systemd kept listening on the old, deleted file, so every `systemctl --user` failed
with "Connection refused" until `sudo systemctl restart user@UID.service`.
- Proven: with `XDG_RUNTIME_DIR` pointed at a scratch folder, verify created `systemd/private`
  there, and the real socket was untouched.
- Safe use: `XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze --user verify FILE`.
- Debugging pattern: compare timestamps (the socket changed at 10:21:40, the exact time of
  my first command), test the cheap hypotheses first, and prove the cause in a sandbox
  instead of stopping at "probably". My first guess (the sandbox) was wrong.

## Lesson 11: A plan is not a mechanism
2026-12-06 night: the user went to bed asking for a night of work. I wrote a good plan,
did 20 minutes of checks, and my reply ended; nothing woke me again, so nothing more
happened. Claude works only inside a turn.
- For work while the user is away, set up something that starts new turns: `/loop` (the
  user types it with the task), or a timer/issue workflow (integrations/github).
- Say this limit out loud before the user leaves, so expectations match.

## Lesson 12: Hooks state facts; CLAUDE.md holds rules; a flag you must remember fails
2026-12-06, reviewing hook-runner and context-reset for this server:
- A start hook should print facts that change (memory, reboot, todo). Fixed rules already
  load from CLAUDE.md; repeating them adds noise.
- Hook text that fires when it does not apply (e.g. "premature impossibility" on every
  stop) trains the reader to skim it. Make text conditional or keep it generic.
- Design for how people really behave: an "away" switch would be forgotten, so the default
  is "away" and the natural interrupt (Esc) is the "present" signal.
- A hook must fail open: a bug in it must never trap Claude.

## Lesson 13: Exit codes are overloaded; check the command exists first
2026-12-06: `dnf needs-restarting -r` exits 1 for "reboot needed", but dnf also exits 1 for
an unknown command (plugin not installed). Reading 1 as "reboot" would lie in containers.
Fix: run `CMD --help` first; only trust the exit code when the command exists. Same for
timestamps in logs: take them from `date` or file times, never from memory.

## Lesson 14: Two bugs that only showed in the real environment (2026-12-06 19:34)
1. **Name clash with the host.** My restart script let tests name the process to end via
   `CLAUDE_PID`. Claude Code itself sets `CLAUDE_PID` to its own PID, so a test ended the
   real session (SIGTERM, exit 143). Rules: find targets by looking (name + lock held),
   never trust an environment variable for "what to kill"; prefix test overrides with the
   tool's own name; check `env` for clashes before choosing a name.
2. **A oneshot unit kills what it leaves behind.** Started from `Type=oneshot`
   claude-work.service, the tmux server stayed in the service's cgroup; when the script
   exited, systemd cleaned the cgroup and Claude died 2 s after start (journal 19:34:48-50).
   Tests that ran the script directly could not see this. Fix: start tmux in its own
   transient scope (`systemd-run --user --scope`). Rule: test through the real launcher
   (systemd), not only the script.
Also: background helpers in tests must not hold the output pipe (`>/dev/null`), or the
test "hangs" until they exit.

## Lesson 15: Root must not write into a folder the user owns (2026-12-06)
My first sudo-window audit did `cp audit.md ~user/.local/state/...` as
root. The user (Claude!) owns that folder, so it could plant a symlink
named like the target and make root overwrite any file, e.g.
/etc/shadow. Fix: write user-side copies as the user (`runuser -u USER
-- sh -c 'cat > "$1"'`), and test it with a planted symlink (test 16).
Rule: any root script touching a user-owned path is a privilege
boundary; drop privileges first. Found by reading the code while
fixing an unrelated CI failure: review your own code with the attacker
in mind, especially code meant to watch you.

## Lesson 16: Make the safe path the default, and keep errors visible (2026-12-06)
The user's SSH dropped; Claude survived because it ran in tmux. But
`cl` refused a second Claude without saying "tmux attach", and a Claude
started outside tmux would die with the SSH session.
- Do not block the risky path; make the launcher take the safe one:
  `cl` outside tmux now re-runs itself in `tmux new -A -s cl`.
  Escape hatch: `CL_NO_TMUX=1`.
- An error must say what to do next: the refusal finds the tmux session
  (walk the holder's parent PIDs up to a pane PID) and prints
  `tmux attach -t NAME`.
- Gotcha: a message printed inside a new tmux pane vanishes when the
  pane closes. Check the lock BEFORE wrapping, so the refusal shows in
  the plain terminal.
- Gotcha: the tmux server does not inherit the launcher's open files,
  so take the lock (fd 9) inside tmux, not before.
- Evidence it mattered: at 19:34 the user ran `cl` in plain SSH; the
  SSH drop at ~20:04 killed that Claude mid-task (`lock.log`: START, no
  END; transcript stops mid tool call). Watchdog restarted at 20:07.
- Test with a fake `tmux` (prints its args), never the live session.
  Check: old `cl` fails the 4 new tests (deliberate break).

## Lesson 17: Keep the room, swap the speaker (2026-12-06)
After a restart the user's phone was dropped from tmux: Claude was the
only program in the session, so when it exited the session ended, and
every attached viewer with it.
- Fix: tmux `remain-on-exit on` keeps the dead pane (and the session);
  `respawn-pane -k` starts the new Claude in that same pane. Viewers
  stay attached and just see the restart. Source: `man tmux`.
- Test: attach a fake viewer (`script -qc "tmux attach"` gives tmux a
  terminal), end Claude, assert the session id and client count stay.
  First check the viewer really attached, or "stays" passes vacuously.
- Gotcha: `pkill -f PATTERN` also matches the shell whose own command
  line contains PATTERN, and kills it. Use `pgrep -f` first, or a
  pattern that cannot appear in your own command.
- Gotcha: CI runners have no TERM; `tmux attach` then refuses. Passed
  here, failed in CI. Reproduce CI locally with `env -u TERM`.
- Gotcha: a long command moved to the background ran its "restore"
  step later; check the file (cmp) before assuming it was restored.

## Lesson 18: The first real sudo window (2026-12-06 23:41)
- The audit works: it flagged `sudo -n true`, which Claude ran to
  check the window was open but had not put in the plan. Harmless,
  still a plan breach. Check the window by reading
  /run/claude-sudo-window (no sudo), or list the check in the plan.
- `/etc/sudoers.d` always shows as changed: the grant itself writes
  and removes its rule there. Expected, not an alarm.
- Defaults are the user's choice: Claude picked a 10-minute trial
  "to give time"; user: 10 min is too long. Use the default (3).

## Lesson 19: Never claim work you are not doing (2026-12-07)
Twice Claude ended a reply "WAITING: ... (building X meanwhile)" and
then sat idle. Once a reply ends, Claude is idle until a message,
hook or background task wakes it. "Meanwhile" was simply false.
- Rule: do the unblocked work first, ask questions mid-turn, and the
  final WAITING line names only what you wait for.
- Guard: the Stop hook blocks WAITING replies that claim ongoing work.
  A rule in a prompt is a wish; a hook is a check.
- Test a background service end to end in its real context (systemd
  PATH, gh login): a marked fake input, watch the output, clean up.

## Lesson 20: Silent gaps: CI path filters and unread comments (2026-12-07)
- A CI `paths:` filter skips any change outside its list without a
  word. "No run" is not "passed": check a run exists for your commit
  (compare `headSha`). New tools/tests need their paths added.
- The user commented on a card and Claude did not see it for 10 min:
  nothing read comments. Every input channel the user uses needs a
  reader wired into a hook (Stop hook now runs `board news`).
- All comments show the user's login (Claude uses the user's gh
  token), so authorship needs a marker: Claude's start with `[claude]`.

## Lesson 21: Let automation wait, not you (2026-12-07)
User: "a lot of busy work and repeated tests". Claude had been
watching each 4-5 min CI run in the foreground after every small fix.
- One command for the repeated chain: `tools/ship "msg"` (tests for
  what changed, push, wait for that commit's CI). Run it with
  run_in_background; the harness wakes Claude when it ends.
- Push per finished feature, not per fix.
- Gotcha: Python buffers stdout when it is not a terminal, so a
  background job shows nothing until it ends. Use line buffering.
- Gotcha: an interrupted tool call may still have run fully. Check
  the effect (here: the commit was on GitHub) before saying it did not.

## Lesson 22: a build variant may live in repo files, not in images
AlmaLinux's x86_64_v2 build has no container image (Docker Hub lists
only plain amd64), and its repo files hardcode `arch=x86_64_v2`
instead of using `$basearch`. To test that path in CI, take the normal
image and rewrite its repo URLs to the v2 tree. rpm installs
x86_64_v2 packages on any CPU that supports v2 (`rpm --showrc`:
"compatible archs"). Check: `grep arch= /etc/yum.repos.d/*.repo`.
Gotcha: a missing platform fails in `docker run` (exit 125) before
any test runs; read the job log, not just "FAIL".

## Lesson 23: GitHub has a second, burst rate limit
Creating 17 issues in about a minute failed with "API rate limit
exceeded" while `gh api rate_limit` showed only 1133/5000 GraphQL
points used. That is GitHub's secondary limit: it guards against
bursts of content creation, separate from the hourly points.
Fix: pace bulk writes (a few seconds between creates) and check
`gh api rate_limit` (free) before blaming the hourly budget.
Gotcha: a half-finished bulk job leaves partial state; list what got
created (REST: `gh api repos/OWNER/REPO/issues`) before retrying.
Source: https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#about-secondary-rate-limits

## Lesson 24: put the deadline inside the permission
A 5-minute sudo grant relied on a timer to remove it. During a systemd
upgrade the timer silently never fired; only a reboot closed the grant.
Fix: write the end time into the rule itself (sudoers `NOTAFTER=...Z`),
so the thing that checks permission also checks the clock. Keep the
timer for cleanup, but security must not depend on it.
Pattern: for anything temporary and dangerous, the expiry should be
enforced by the component that grants access, not by a helper beside it.
Gotcha: use UTC (`Z`) in such stamps; a time zone change cannot move it.
Check: test the failure, not just the success -- stop the timer on
purpose and prove access ends anyway.
Source: `man sudoers` (Date_Spec); decision 0020.

## Lesson 25: give real durations, from the logs
I told the user a maintenance run takes "about 5 minutes"; it took
8.5 (90 s start delay + 5 min 43 s job + reboot + autostart). They gave
up waiting and restarted me mid-job. Before quoting a time, measure a
past run (`journalctl -u UNIT` start/finish) and add the fixed delays.
Same habit, second form: I stamped records with times I guessed (21:20
when the clock said 20:58). Stamp from `date '+%F %H:%M %Z'`, never by
estimate.

## Lesson 26: a safety check that fails open needs a canary
The Stop judge was built to fail open (an error = let Claude stop).
It "worked" for a day while judging nothing: it could not list the
rules folder, and its file reads were denied, so it saw no rules and
allowed everything. Nobody noticed, because silence looks like a pass.
The canary (a marker word that must always be blocked) exposed it.
How it was found: run the hook alone (`claude -p --setting-sources
project --settings FILE --debug-file LOG`), then a diagnostic variant
that always blocks and reports what it read.
Pattern: every fail-open check gets a known-bad input that must trip
it, run regularly. Gotcha: an agent hook cannot expand `*.yaml`; give
it fixed paths, and allow exactly those (`Read(//abs/path)`).
Source: https://code.claude.com/docs/en/hooks (agent hooks).

## Lesson 27: measure what a poll costs before scheduling it
A 2-minute board refresh looked cheap. Measured: 204 GraphQL points per
call, about 6100 per hour against a 5000 budget, so every other tool
failed with "rate limit exceeded". Measure with a 1-point query before
and after: `gh api graphql -f query='{rateLimit{used}}'`.
Gotcha 1: `gh api rate_limit` (REST) showed 3863 left while real calls
said 0 left; trust the headers of a real call.
Gotcha 2: a "read" command can have side effects. `board news` marks
items seen; I ran it with output discarded and swallowed an user
comment (found it again via REST). Never discard output of a command
that consumes state.
Correction to Lesson 23: its "secondary limit" diagnosis was likely this same drain; the burst limit is real, but check the real-call headers first.

## Lesson 28: tests must clean up even when interrupted
A test that starts processes (tmux servers, fake programs) and cleans
up only on its last line leaves them running when stopped midway (Esc,
Ctrl-C, timeout). The next run then found the stale fake Claude first
(`pgrep | head -n 1`) and failed for a reason unrelated to the code.
Fix: `trap 'cleanup' EXIT INT TERM` right after setup, and give fake
processes a per-run name (`fc$$`) so old copies cannot match.
Check: kill a run midway (`timeout -s INT 8 bash test.sh`), then look
for leftovers. Gotcha: `pgrep -f PATTERN` matches your own shell
command; use `pgrep -a NAME | grep` instead.
Gotcha 2: a "break it on purpose" copy of a test must sit beside the
original; a copy elsewhere breaks paths built from `dirname "$0"`
and fails every check, which proves nothing.
Gotcha 3: `pkill -f PATTERN` can kill the shell running it (exit 144),
because the pattern is in that shell's own command line.
Gotcha 4: in grep's basic regex, `'^T=$(x)$'` never matches: the first
`$` is read as end-of-line. Use `\$` or `grep -F`. And check an edit
with a pattern that was proven to match, or a "nothing changed" looks
like "nothing needed".

## Lesson 29: ask the API what a call costs; convenience commands overfetch
`gh project item-list` cost ~205 GraphQL points and `field-list` ~100,
because they fetch every field of every card. A hand-written query
for only number, title and Status costs 1 point per 100 cards. Board
reads went from ~305 points to ~2, so the 5000/hour budget is no
longer a limit.
Check: put `rateLimit{cost}` inside the query itself; GitHub returns
that query's price. Gotcha: reading `rateLimit{used}` before and after
gave nonsense here (-3693, 3387): the counter jumps between reads.
Pattern: when a CLI wrapper is slow or costly, look at what it fetches
and write the narrow query yourself; keep the wrapper's output shape so
callers do not change.

## Lesson 30: scan for private data before the push, not only in CI
A CI scan runs after the push, so a leaked name is already in the
history. The same scan in the push tool (`tools/ship`) stops it first;
CI stays as the second net for other routes. Rules for such a scanner:
never print what it found (mask it, CI logs are readable), match short
deny-list words as whole words, scan file names too, and refuse to
pass when its list is missing or empty in CI (an empty secret is
otherwise a silent pass). Planted test values are joined at run time
(`"A.B.""C.D"`) so the test file itself scans clean.
Gotcha (found the same evening): adding a second CI workflow broke
the push tool's "CI green" check silently: it followed only the first
run of the commit. A gate must wait for every run of the commit and
name each one; test it with one green and one red workflow.

## Lesson 31: typing into a TUI is not the same as sending
The wake timer types into Claude's input box with tmux send-keys,
then presses Enter. On 2026-12-07 the Enter was lost: the text sat
unsent for 16 minutes until the user saw it. Likely cause (not
verified): a burst of typed characters looks like a paste, and an
Enter arriving inside it is not a submit.
- Pattern: act, then check the screen, then retry. Here: pause, Enter,
  read the input box (between the last two rule lines), Enter again.
- Make the retry safe: an Enter on an empty box does nothing.
- Check only the input box, not the whole screen: a sent message is
  echoed in the transcript above and would look "still unsent".
- Gotcha (same night): masking secrets with a pattern ("hide words of
  4+ letters") missed an IP. Mask by default; print counts, not lines.

## Lesson 32: "Connection refused" can mean a stale socket file
`systemctl --user` failed with "Failed to connect to user scope bus via
local transport: Connection refused", yet timers kept firing.
- Check: is the process alive (ps)? Does a second route work? Here
  `busctl --user` (D-Bus) worked; only the private socket file
  (`$XDG_RUNTIME_DIR/systemd/private`) was dead: a newer inode that
  nobody listened on (stat showed it replaced at 00:40:37).
- Fix: re-exec the manager (`busctl --user call ... Reexecute`). It
  rebinds its sockets and keeps running units (same as a systemd
  package update). Write the handoff first.
- Gotcha: "will retry" in a log means nothing unless something
  actually retries. A sudo audit sat unposted for 4 hours.

## Lesson 33: a rename is a refactor, not a find-and-replace
Renaming "owner" to "user" touched 500+ words in 95 files.
- Split by meaning first: words about the person changed; API terms
  (`--owner`, `repositoryOwner`) and placeholders (`OWNER/REPO`) did not.
- A keep-list that skips whole lines can split one variable in two:
  `owner = [...]` kept, its uses renamed to `user`. Tests caught it
  only because a test exercised that code path (7 failed on purpose).
- Sweep ALL file types (grep -rIl, no --include): a .txt message file
  and an extension-less script were missed the first time.
- Copies drift: the hook prompt lives in settings.json (re-run the
  installer), stale permission rules stay unless removed.
- GitHub Projects: renaming a single-select option through the API
  REPLACES the option list; pass each option's `id` or every card
  loses its column. Back up first, diff after (56/56 kept).
- Gotcha (Lesson 33 follow-up, 03:50): I edited tests/test_board.sh
  while tools/ship was still running; the push took the half-edited file
  and CI failed (8d1324d). Don't edit the tree while a ship runs.

## Lesson 34: prove a silent check with a planted failure
The privacy hook returned nothing on its first run. Silence can mean
"clean" or "never ran". A planted fake name made it speak (it was
running). Same pattern as break-it tests, but live.
- Hook dedup gotcha: the installer finds its own hooks by the text
  "/continuous-work/" (trailing slash); a prompt saying ".../continuous-work)"
  was not recognised and got installed twice.
- A second `claude -p` is not free: on a 452 MB server it does not fit.
  Hooks of type agent run inside the existing session instead.
- Gotcha (2026-12-07, ~04:50): a hook `if: Bash(tools/ship --plan*)` also fired on
  a heredoc whose TEXT contained "tools/ship --plan": the filter matches
  inside the command string, not only the program run. Harmless here
  (report-only); never rely on `if` as a security boundary.

## Lesson 35: "could not check" is not "failed"
A checker with one failure exit code turns every network blip into a
security alarm, and people learn to ignore it. Give "could not check"
its own exit code (here 3): log it and retry; alert only on a real
mismatch. Also: `readlink -f` succeeds for a missing file (only the
last path part may be missing); test with `[ -f ]` after it.
- Observed 2026-12-07 ~05:50: the review hook also fired on a `for ... do sed`
  loop with no "tools/ship" in it. My guess (not checked in docs):
  when Claude Code cannot split a compound command, it runs the hook
  to be safe. Report-only, so harmless; a strict hook would need its
  own check of the command text.

## Lesson 36: never write a time from feel
From about 04:30 to 06:15 I wrote changelog times by estimate; they ran
up to 40 min ahead of the clock. Fixed from CI run times (each push has
one). Rule: run `date` in the same command that writes the log row,
e.g. `echo "| $(date '+%F %H:%M %Z') | ..." >> ~/claude-setup-private/wiki/server-changelog.md`.

## Lesson 37: a backup next to the original can run
`~/.bashrc` sources every file in `~/.bashrc.d/`, so a
`claude-setup.sh.bak-...` saved there ran AFTER the new file and
quietly put the old aliases back. Seen only because I checked a fresh
shell (`bash -ic 'alias cl'`), not just the file. Rule: backups of
files in a "*.d" folder go somewhere else (here
~/.local/state/claude-setup/backups/). Also: `mv` keeps the inode, so
moving a script that a running shell is reading is safe; editing it
in place is not.
- Gotcha (#38): in a minimal container `su USER -c` can fail (PAM/login setup); as root use `runuser -u USER -- cmd`, but install `util-linux` first (minimal images lack runuser: second CI failure). Seen only in CI: run root-only tests in a container before trusting them.

## Lesson 38: `grep -c ... || echo 0` prints two lines
`grep -c` prints `0` AND exits 1 when nothing matches, so the
`|| echo 0` fallback adds a second `0`. The test compared "0\n0" to
"0" and failed although the program was right. Use
`awk '$0==p{n++} END{print n+0}'`, or `grep -c ... || true`.

## Lesson 39: a rule that repeats needs a guard, not a note (2026-12-07)
- Lesson 18 said "no `sudo -n true`". Claude still ran it twice more:
  a fresh session does not remember lessons it has not read yet.
- Fix: a PreToolUse hook (`block-sudo-probes.py`) refuses the command
  before it runs. Third repeat of a mistake -> make it impossible.
- Check who ran a sudo call: `journalctl --user | grep sudo`. A user
  call shows `TTY=pts/N`; Claude's calls have no TTY.
- Test a blocking hook live without risk: shadow the real command
  with a shell function (`sudo() { echo fake; }`), then call it.
- Gotcha: the first version blocked this very lesson, because the
  text quoted the command in backticks. Pattern hooks must skip text
  the shell never runs (quoted heredocs, single quotes).

## Lesson 40: "the process holding the lock" is not "me" (2026-12-07)
A self-restart script ended whichever Claude held the lock. The Claude
that ran it did not hold the lock (it was started by hand), so a
different session died, the caller lived on, and the watchdog started
a third. On 452 MB RAM that froze the server for 40 minutes.
- Find "me" by walking up my own parent processes (PPid in
  /proc/PID/status), then check that I hold the shared resource.
  Refuse if not.
- Symptoms of swap thrashing: trivial commands taking minutes, TLS
  handshake timeouts, a TUI that ignores typing. No OOM kill is logged.
  Check `journalctl -b -1` for "memory swap peak" lines at shutdown.
- Testing under a real Claude: tests that look for processes named
  claude will find the tester. Make the name configurable (CLAUDE_COMM).
- A test helper that holds a flock and runs `sleep` hands the lock fd
  to sleep; killing the helper leaves the lock held. Use `sleep 60 9>&-`.

## Lesson 41: `systemd-analyze --user verify` can cut you off from systemd (2026-12-07)
Verifying new unit files with `systemd-analyze --user verify` started a
test manager that re-created `$XDG_RUNTIME_DIR/systemd/private`. The
real user manager kept running (timers fired) but its socket file was
replaced, so `systemctl --user` and `systemd-run --user` failed with
"Connection refused".
- Proof: the socket's mtime matched the verify command to the second;
  repeated with XDG_RUNTIME_DIR pointed at an empty folder, verify
  created `systemd/private` there.
- Recover without reboot: D-Bus still reaches the manager. Re-exec it:
  `busctl --user call org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager Reexecute`
  ("Remote peer disconnected" is normal); services keep running.
- Do instead: `XDG_RUNTIME_DIR=$(mktemp -d) systemd-analyze --user verify ...`
- Also: a flaky test is a real bug until proven otherwise (a unique
  key made of the time in seconds collided in a fast test).
- Break-it gotcha: check the break really changed the file
  (`cmp -s copy original || echo changed`). A sed pattern that matches
  nothing leaves the code intact, and "tests still pass" then looks
  like a weak test when the break never happened.
- Test dates: fake timestamps far in the future (2099) can hide
  "started from now instead of from creation" bugs. Use past dates
  that sit on the right side of the real clock.

## Lesson 42: root container tests on a 452 MB server (2026-12-07)
CI was blocked, so the root-only maintenance tests ran locally:
    podman run --rm --memory 200m --memory-swap 200m -v "$PWD:/r:ro,Z" almalinux:10 sh -c 'dnf -y -q --disablerepo="*" --enablerepo=baseos --setopt=install_weak_deps=False install util-linux shadow-utils; sh /r/...test.sh'
- `--memory-swap` equal to `--memory` = no swap for the container: if
  dnf runs out, only the container's process dies, not the server.
- Mount the whole repo, not one module (installers use repo paths).
- UPDATE 2026-12-08: SELinux is on now, so `:Z` relabels the real repo
  (lesson 62). Copy the repo to the scratch folder and mount the copy.
- Natural break-it for a behaviour change: run the new tests against
  the OLD script (the installed root copy); only the new case fails.
- Same bug class as lesson 40, third place: "wait for the lock" is not
  "wait for Claude" when a Claude can run without the lock.

## Lesson 43: before deleting a folder, look for links INTO it (2026-12-07)
Removing personal/ from the repo broke two symlinks in ~/.bashrc.d that
pointed into it: the user's login settings (cd + tmux attach) and the
`cl` aliases. The nightly snapshot then saw the dead link as "file
gone" and deleted it from the backup too.
- Check first: `find ~ -maxdepth 4 -lname '*FOLDER*'`.
- Installers that write with `> "$F"` write THROUGH a symlink; that is
  how a module file ended up inside personal/. Replace a symlink with a
  real file before writing (install-lock.sh now does, test I4).
- Restored from the private backup repo's first commit (the backup
  worked; its history saved the day).

## Lesson 44: wait loops must match whole status lines (2026-12-07)
`grep -q 'failed'` as a "done" signal fired on "passed 24, failed 0",
so the loop stopped at once and I misread the state. Match the exact
line start the tool prints (`^pushed `, `^rc=`), or better, wait for
the background-task notification instead of polling.

## Lesson 45: a CI that never runs hides real failures (2026-12-07)
With Actions refused for billing, shellcheck findings in two new test
files went unnoticed for a day: local ship runs the tests, not the CI
shellcheck line. The first free run in the public repo caught them.
Reproduce a CI step locally by running its exact `run:` line
(`sed -n Np workflow.yml`), not a guess of it.
Also: CI stops at the first failing `run:` line, so later lines' findings
only show on the next run (fix, push, repeat). And the versions differ:
CI shellcheck 0.11.0 vs 0.10.0 here, with different findings. CI is the
gate; a local run is a preview, not proof.

## Lesson 46: re-read the code before restating a security claim (2026-12-07)
On #8 I told the user the sudo window allows "only fixed scripts".
The rule it writes is `NOPASSWD: ALL` (claude-sudo-window.sh). A reply
from memory turned a plan into a claim. Before saying what a security
control does, grep the line that does it, and cite it. When a reply
was wrong, correct it on the same thread (decision 0024).

## Lesson 47: an output line other scripts parse is an interface (2026-12-07)
Adding `reminders N` to `secretary status` broke one test that
anchored on the line's end. Before changing such a line, grep every
reader (wake-idle, heartbeat, tests). Append fields at the end; keep
readers' patterns loose (`.*oldest N min.*`). Same review found a
quieter bug: a reminder set days ago would report a huge queue age and
trip the heartbeat. Ask "what does each reader conclude from this
number?", not only "does it still parse?".

## Lesson 48: a check nobody runs finds nothing (2026-12-07)
`board lint` existed, but the 6-hourly review never ran it, and CI
never ran tests/test_secretary_repos.sh. The first live lint found 3
closed issues off the Done column. When adding a check, also add the
line that runs it (review prompt, CI job), and run it once for real.

## Lesson 49: check the design against real data before building (2026-12-07)
Decision 0024 (sudo window = exact plan commands) looked complete. Past
plans (sudo-audits/*.md) showed `sudo sh ~/.../install.sh`: the command
line is fixed but the script it runs is a file Claude can edit, so the
allow-list would not protect anything. Before building a control, list
real past inputs and ask, for each one, "what can still change after
approval?". The sudoers man page warns about this too (Digest_Spec:
the race when the user can write the command).

## Lesson 50: a pipe hides the exit code (2026-12-07)
`tools/ship "msg" 2>&1 | tail -20` reported exit 0 although CI had a
failed job: a pipeline's status is its LAST command's (tail). ship
itself returned 1. Use `set -o pipefail` (bash manual, Pipelines) or
send output to a file and read the file after.

## Lesson 51: going public changes who can talk to your agent (2026-12-07)
The secretary treated every non-bot comment as the user's. Fine while
all repos were private. Once the public repo existed (auto-discovered
and watched), any stranger's comment would have been queued to the
unattended Claude as an instruction: prompt injection by GitHub
comment. Fix: only author_association == OWNER counts (checked on real
API data first: the user's comments come back OWNER); outsiders are
counted by issue number, their text never shown. When something goes
public, list every reader of its inputs and ask "who can write here now?".

## Lesson 52: "we can clean it up after" does not work for public posts (2026-12-07)
Idea on #64: chat in public issues, a CI job strips private data after.
Test before judging: GitHub's public events feed carried a comment's full
text (`gh api repos/cli/cli/events`, payload.comment.body), and GH Archive
stores that feed hourly. Anything posted publicly is copied at once;
filters must run BEFORE publishing (as ship's scanner does), never after.
When docs are silent (they were here), one read-only API call settles it.

## Lesson 53: replay a flaky failure on its own data (2026-12-08)
The sudo-window test failed once after passing three times. The CI log
held the audit text: the flagged line was the 4th in its section, and
the test read only 3 (`grep -A3`); same-second sudo lines from the
installer came first. Saved that text, ran old check (fails) and new
check (passes) on it: proof without waiting for the race to happen
again. Do not call a failure "flaky" and re-run; read why.

## Lesson 54: two writers, one repo: know which one replaces the tree (2026-12-07)
Plan step 3 (move configs into claude-comms) looked independent of step 4
(ship stops pushing code there). It was not: ship's push-folder-to-github.py
makes a tree with no base, so every ship would delete the configs; the
snapshot writer uses base_tree and keeps other files. Before two tools
write to one repo, read how each builds its commit (`base_tree` or not).

## Lesson 55: check right before the irreversible step, not only at the start (2026-12-07)
ship checked the plan and ran the scan at its start, then ran tests for
minutes, then read the files again to push. I edited a wiki page in
between; it went public unreviewed (harmless, scanned clean after). Fix:
ship recomputes the changed list and fingerprint just before the push
and refuses on any difference (test P6). Pattern (time-of-check vs
time-of-use): a check protects only the state it saw; repeat it at the
moment of use. And my own rule: no edits while a ship runs.

## Lesson 56: a checker's scope is part of what it checks (2026-12-07)
The link checker passed while README.md linked to a deleted page: it only
walked wiki/, and its CI ran only on wiki/ changes. "0 findings" meant
"0 findings where I looked". Now it checks every .md and CI runs on any
.md change (test 6). When a check passes, ask what it did not look at.

## Lesson 57: an alarm is tested only when it has rung and stopped (2026-12-07)
The dead man's switch looked installed for a day: workflow present,
heartbeat sent every 15 min. It had never run on schedule and then
billing blocked it. Test the whole loop on the real system: normal run
("ok"), forced alarm (max_age_min=0 -> alert opened, assigned), normal run
again (alert closed). Only then is it a working alarm.

## Lesson 58: the third repeat means build a guard, not a better note (2026-12-07)
I broke `systemctl --user` with `systemd-analyze --user verify` for the
third time, despite lessons 10 and 41 describing exactly this. A lesson
works only if I recall it at the right moment; a hook works every time.
Now a PreToolUse hook blocks the plain command and names the safe form.
Rule: a mistake made twice gets a mechanism (hook, test, script check).
Tested live with `false && <bad command>`: if the guard had missed, the
shell would still not have run it.

## Lesson 59: test the last hop: who gets notified, by whom (2026-12-07)
I shipped SSH login alerts that "ping your phone" via an @mention. The
server posts with the user's own token, and GitHub never notifies you
about your own activity (GitHub docs), so no ping would ever arrive.
Lesson 57 said test the whole loop; I tested up to "comment posted",
not "phone buzzed". The heartbeat alert works because GitHub's Actions
bot opens it, a different actor. Rule: an alert path ends at a person;
name the sender and receiver, and test that last hop or say "untested".

## Lesson 60: write times from `date`, never from a guess (2026-12-08)
The pre-reboot handoff said "written 00:40" and a changelog row said
"00:30", but `last -x reboot` and the file's mtime show the reboot at
00:09. The times were guessed. A wrong time breaks the audit trail
(which change came first?). Rule: every time label comes from `date`
run at that moment; when copying an old event, use its log or mtime.
Again 2026-12-08: five rows written from memory were 20-70 min off.
Fix: write `$(date '+%Y-%m-%d %H:%M %Z')` in the same command that adds
the row; never type a time.

## Lesson 61: a guard that matches words also matches your data (2026-12-08)
The sudo-probe hook blocked a reminder because its TEXT contained
"needs sudo". Word-matching guards cannot tell a command from a
string. It hit 3 times in one session, so (Lesson 58) the guard was
fixed: it now flags the word only in command position, and treats
quoted strings and heredoc bodies as data except their `...`/$(...)
parts. Each false positive became a regression test.

## Lesson 62: `podman -v DIR:/w:Z` relabels your real files (2026-12-08)
To run a test in an Alpine container I mounted the module folder with
`:Z`. That flag changes the SELinux label of the HOST folder to a
private container label (`container_file_t`), so other containers,
and confined services, may no longer read it. Plain `restorecon -R`
did nothing: that type is "customizable", so it needs `-F` (man
restorecon). Rule: copy the files to a scratch folder and mount THAT with `:Z`;
never a repo or home folder. If it happened: `restorecon -RF DIR`,
then check with `ls -Z`.

## Lesson 63: a host key change stops everything until a human explains it (2026-12-08)
Mid-build, ssh refused vps2: all three host keys were new. My first
guess (a bad known_hosts copy) was wrong; checking showed the keys
really changed, and the SSH version jumped from 8.7 (el9) to 9.9
(el10): most likely the VPS was reinstalled. Strict host key checking
did its job: no login, no command reached the new host. Rule: never
"fix" this with ssh-keygen -R or accept-new on your own. Gather facts
without logging in (`ssh-keyscan`, `ssh -v` shows the remote version),
ask the owner, and compare the fingerprint with the provider console.

## Lesson 64: one bad audit rule silently drops every rule after it (2026-12-08)
On vps2 the auditd role failed at line 18 of audit.rules: a watch on
a home folder that did not exist yet (the admin user comes later).
augenrules stops at the first bad line, so lines 1-17 loaded and the
most important rules (root commands, after line 18) did not. Rules:
only watch paths that exist (check first, as the role now does), put
the user role before the audit role, and verify with `auditctl -l`
that the LAST rule is loaded, not just that some are.

## Lesson 65: never leave a used sudo plan where gsu can find it (2026-12-08)
The user typed gsu a minute before I replaced an already-executed
plan with the next one; gsu showed the old plan again. They noticed
and stopped. A "yes" would have re-run every old command. Fix (card):
gsu marks a plan as used after running it and refuses a used plan.
Until then: replace or remove the plan file right after a window.

## Lesson 66: an interrupted command may already have finished (2026-12-08)
The user stopped a `tools/ship` run. I reported "nothing pushed,
nothing live". Wrong: the push had finished before the stop arrived,
and GitHub Pages went live for ~25 min. Seen only later, when the next
ship plan listed the file as a deletion. Fix: after any interrupted
command, check its effects (remote state, logs) BEFORE reporting what
happened. "Stopped" is not "did not run".

## Lesson 67
`if ! myfunc; then` hides two things: `set -e` is OFF inside myfunc
(POSIX: commands in an if-condition never trip -e), and `!` folds
every non-zero code into one, so "stopped" (5) and "failed" (1) look
the same. Fix: `rc=0; myfunc || rc=$?`, then branch on rc. Found while
building gsu v6 (#70), which needs both codes.

## Lesson 68
Ubuntu's /bin/sh is dash; here it is bash. `kill -TERM -- -PGID` (kill
a whole process group) worked here and silently did nothing on CI's
dash: the step ran to its end. Fix: `env kill -s TERM -- -PGID` uses
the external kill program, same everywhere. Test shell scripts where
/bin/sh differs (CI matrix) before trusting them.

## Lesson 69
A gsu plan said "install FILE, sha256 487b...". I edited FILE before
the user ran gsu, so a different version went in than the one shown.
A hash in the TEXT proves nothing. Fix: the command checks it itself:
`echo "HASH  FILE" | sha256sum -c && install ...`: a changed file is
refused. Also: don't edit a file named in a pending plan.

## Lesson 70
A board column is a claim ("waiting on the user"). Claims drift unless
a tool checks them where they are made. The board tool now refuses a
move to "Waiting on user" unless my last comment on the card asks
something (ask marker; also checks the secretary outbox, since replies
post later), and lint flags waiting cards whose question was answered.
Prefer a check at the point of change over remembering a rule.

## Lesson 71
"It answers" from the server itself proves little for a network
service: local traffic skips the firewall. I curl'd the web app on the
WireGuard address from the server (200) and called it working; the
phone could not connect (firewall zone blocked 8080 on wg0). Test from
where the user stands (or from the other end of the tunnel), or at
least read the firewall rules for that interface.

## Lesson 72
GitHub Projects: `updateProjectV2Field` replaces ALL options of a
single-select field. Send only names and every option gets a new id,
so every card loses its status (proven on a throwaway board,
2026-12-08). Send each existing option WITH its id, plus the new one.
Before: save all card statuses; after: diff them. Test risky API calls
on a throwaway copy first.

## Lesson 73
gitleaks flagged a PUBLIC key fingerprint (40 hex chars) because the
variable name held "key" (`vps_claude_key_fpr: <40 hex>`): its generic
API-key rule matches name + high-entropy value. The same value under
`FPR=` never tripped it. Fix: name it for what it is
(`vps_claude_signer_fpr`), no allow-list. The scan runs after the push
(public repo), so a real secret there would already be out: the local
privacy scan before the push is the gate that matters.

## Lesson 74
gsu v7 joins sudo-plan.md + sudo-plans/*.md into one plan. A plan that
already ran must be moved out (state/plans-done/) BEFORE a new one is
stacked: otherwise the joined text has a new hash, passes the
"runs once" check, and the old steps run again. Caught before it
happened (2026-12-08). Follow-up idea: gsu moves ran plans aside itself.

## Lesson 75
**Lesson:** An alert is cleared by deleting its file, not by
renaming it. Two sudo-window alerts were "marked seen" as
`ALERT-...seen-*`; the start hook lists every `ALERT-*`, so they
showed again in each new session. After the cause is fixed and
logged (changelog row, audit issue), delete the file
(2026-12-08).

## Lesson 76
**Lesson:** Big payloads go on stdin, not on the command line. Linux
caps ONE argument at 128 KiB (MAX_ARG_STRLEN), so a base64 image in
`gh api -f content=...` fails. Use `gh api --input -` with JSON on
stdin. Reading back: `gh api` mangles raw binary ("invalid UTF-8");
take the JSON `content` field and `base64 -d` it (files up to 1 MB).
(#80, 2026-12-08)

## Lesson 77
**Lesson:** Run the new feature once for real, as its receiver would.
All 40 tests passed, but the live run showed two bugs the fakes hid:
an old migration tagged the new item kind with a repo (false
"PROJECT unknown"), and the "pull the private repo" hint pointed at a
folder that is not a clone. (#80, 2026-12-08)

## Lesson 78
**Lesson:** In a test script that runs a server in the background, a
bare `wait` waits for the server too and hangs forever. Save the
job's PID (`cmd & SP=$!`) and `wait $SP`. Related: `pkill -f PATTERN`
also matches the shell whose command line contains PATTERN (it killed
my own shell, exit 144). Kill by PID or by port instead. (#80,
2026-12-08)

## Lesson 79
**Lesson:** A child process inherits its parent service's memory cap.
comms-app runs with MemoryMax=60M; a Claude it starts needs ~130 MB.
`systemd-run --user --scope -p MemoryMax=250M CMD` gives the child
its own cap: it cannot be killed by the parent's limit, and an
out-of-memory kills only it. (#80, 2026-12-08)

## Lesson 80
**Lesson:** `cmd | tail` returns tail's exit code, not cmd's. My
ship reported exit 0 while CI had failed (shellcheck SC1007 on
`VAR= OTHER=...`). Read the output, or use `set -o pipefail`. Also:
run `shellcheck` on test scripts locally; CI does. (#80, 2026-12-08)

## Lesson 81
**Lesson:** Editing tools may turn `​` in your text into the real
invisible character in the file. For invisible or non-ASCII
characters, write the escape with a script and check with
`grep -nP '[^\x00-\x7F]' FILE`. A test that the source is ASCII
only caught it here. (#80, 2026-12-08)

## Lesson 82
**Lesson:** Before pushing a folder to a repo, check whether the
tool replaces the whole tree. push-folder-to-github.py does: used
for the private wiki it would have deleted images/ (sketches that
exist only on GitHub). Use a folder-scoped commit (base_tree +
only that path), like save-personal-configs.py. (#69, 2026-12-08)

## Lesson 83
**Lesson:** Moving a tool to a new home path breaks more than file
copies: absolute paths in configs and unit files, absolute symlinks
(~/.local/bin/claude-native, *.wants), and Claude Code's project
folders, which are NAMED after the path (-home-USER-project): the
memory is inside. Grep the old home path after a copy; fail if any
is left. (#8, 2026-12-08)

**Lesson:** A tool that takes a plain message argument will happily
use a flag as the message: `tools/ship -m "x"` pushed a commit
titled "-m". Make tools refuse unknown options (exit 2) instead of
guessing. Also: ship waits for CI, so give it a long timeout or run
it in the background. (#78, 2026-12-08)

## Lesson 84
**A phrase check reads the whole reply, quotes included.** The stop
hook flags "still working" phrases in a WAITING reply. Quoting the
phrase to explain the block tripped it again, twice. Reword; never
quote the trigger. Same for any regex gate. (#78, 2026-12-08)

## Lesson 85
**A headless `claude -p` loads YOUR settings and hooks.** The Haiku
summarizer looped to max-turns: my Stop hook handed it a user item.
Add `--restricted` (ignores user/project/local settings) to every
helper Claude, plus a test that checks the flag. (#83, 2026-12-08)

## Lesson 86
**Find a stall with stream-json; make failures say why.** `-p
--output-format stream-json --verbose` prints each turn and hook, so
the hook feedback was visible at once. Scripts should print exit code,
stderr or the JSON error subtype, never just "failed". (#83, 2026-12-08)

## Lesson 87
**Tag your own comments, or your inbox feeds them back.** A report
posted with plain `gh issue comment` (no "[claude]" prefix) came back
as a user item. Post through `secretary done` or start with
"[claude]". (#83, 2026-12-08)

**Fixtures must obey the rules they test.** The first failing check
of compare-claude-runs was the fake "good" run itself: its answer line
was 60 columns, so the width check was right. When a new test fails,
look at the fixture before the code. (#68, 2026-12-08)

## Lesson 88
**A baseline needs its own answer on record.** My first ME runs
scored 4/8: the session transcript (`.jsonl`) had my tool calls but
not the chat text written before them, and line-range markers were
bundled with the next task's commands. Fix: standalone marker calls
and the answer as a heredoc inside the end-marker call (tool inputs
are stored exactly). Check that the record holds what you will score
before running the experiment. (#68, 2026-12-08)

**Don't tune a check to your own run.** My task 2 answer cited
`github.com/...` without `https://`, so source_cited failed. The check
stays; the miss is recorded. Bending checks to the baseline hides the
gap the test exists to show. (#68, 2026-12-08)

## Lesson 89
**Button = the finished action, not the promise.** My gsu ask offered
"ok, gsu now", so after running gsu the user still had to type
"Gsu is done". When I wait on the user to DO something, the first
button is the done state ("gsu done"): one tap, after the work.
(claude-comms#8, 2026-12-08)

## Lesson 90
A resumed chat keeps its old beliefs.
Context: the receptionist kept telling the user it could not reach
the secretary, hours after routing was built (comms-app, 2026-12-08).
Its session began before the feature; every turn resumed it, and it
stayed consistent with its own earlier "I can't". A fresh session
routed fine.
Do: when a bot gains a power, say in its prompt that it has it now
and that earlier denials were wrong; or start new sessions.
Check: read real transcripts after a change, not only test chats.

## Lesson 91
**`opacity` below 1 lifts an element into its own paint layer.**
Context: faded group labels ("Now", "Next") showed on top of the
new-issue sheet (claude-comms#92, 2026-12-09). The sheet was
`position:fixed` with no z-index and came earlier in the page, so
later layered elements (the labels) were painted over it.
Do: give every overlay an explicit z-index (here 10).
Source: https://developer.mozilla.org/en-US/docs/Web/CSS/CSS_positioned_layout/Understanding_z-index/Stacking_context
("Element with an opacity value less than 1").
Check: text tests cannot see paint order; look at a screenshot.

## Lesson: status relay without an AI in the loop (#80)
Want: the chat shows "secretary took it / done" as it happens.
Do: the server compares stored state (item status, outbox rows,
board column) with the last seen copy and writes fixed sentences.
Why: zero tokens, and no model reads untrusted text to build it.
Gotcha: the first look must only set a baseline, or old outbox
rows flood the chat as "new".
Gotcha: open the DB read-only (sqlite URI `?mode=ro`) so a
viewer can never lock or change the queue.
Source: https://docs.python.org/3/library/sqlite3.html
("uri=True" and https://www.sqlite.org/uri.html "mode=ro").
Check: tests U1-U12; removing one event made U4 fail.

## Lesson: answer the tap first, the network second (#93)
Symptom: "I can't tell if it's happening": the sheet opened only
after the GitHub call (1-2 s); the 0.5 s tap flash was gone by then.
Do: show the target view at once with what you already have
(title from the list) and "loading...", then fill it in.
Rule of thumb: about 0.1 s feels instant; past 1 s users lose the
thread. Source: https://www.nngroup.com/articles/response-times-3-important-limits/
Check: test TP1 (sheet shown before fetch); break-tested.

## Lesson: a break test must remove the asserted text (#95)
I "broke" `scrollY < 300` into `scrollY < 30000` to see the test
fail. It still passed: the new text contains the old one, and
the test checks a substring. Do: break by replacing the asserted
text with something that does not contain it (rename an id).
Also: a check run via `eval` must not call `exit` -- it ends the
whole test script and the summary line just disappears.
Check: test 17 (wiki) and TT2 (app) fail on a real break.
Third trap (CI shellcheck SC2046 caught it): a `'...'` inside a
single-quoted check ENDS the quote, so `$(...)` in it runs when the
line is read and the test checks a weaker pattern. Escape instead:
`\"\$(\"modal\")\"`. Run shellcheck locally before shipping.

## Lesson: a strict CSP also blocks test-tool evals (#95)
Playwright's `wait_for_function("scrollY==0")` turns the string into
code inside the page. The comms-app's Content Security Policy (no
`unsafe-eval`) refuses that, so CI failed with "EvalError ... violates
the following Content Security Policy". `page.evaluate(...)` still
works (it runs through the browser's debug channel, not page eval).
Fix: poll with `evaluate` plus `wait_for_timeout`. Do not weaken the
CSP (or use `bypass_csp`) just to please a test: the error proved the
policy works.
Update (#145): I wrote it a 4th time; guard test CSP0 (a grep for `wait_for_function(`) stopped the ship before push. Simplest fix: `page.wait_for_selector(SEL + ".busy")` -- locator waits run no page eval. A repeated mistake needs a test, not a better memory.

## Lesson: a label name is not the folder name (#83)
`gh issue edit --add-label project:claude-setup` failed: "not found".
The repo's label is `project:claude-setup-public` (named after the
public repo, not the local folder). Check first with
`gh label list -R OWNER/REPO`; `gh` never creates labels on edit.

## Lesson: adding a board column can wipe every card (#83)
GitHub's `updateProjectV2Field` replaces the whole option list of a
single-select field (like Status). An option sent without its `id`
is a new option, so cards that used the old one lose their status.
Check the input type first:
`gh api graphql -f query='{__type(name:"ProjectV2SingleSelectFieldOptionInput"){inputFields{name}}}'`
Send every existing option with its `id`, add the new one, and diff
`board list` before and after (88 cards, no change).

## Lesson: test a relay end to end, not by its parts (#96)
Each part of the chat relay had passing tests, yet the live test
failed twice: replies posted with `gh issue comment` skipped the
outbox the relay reads, and a card moved to Done vanished from the
board snapshot (it keeps only active columns), so no "Done" event.
Fix: one path for replies (`tools/secretary say #N TEXT`), and the
app reports a card that leaves the snapshot. Check: run the real
steps once on a throwaway issue and read the live endpoint.

**Lesson: copy one host's trust, not the whole known_hosts.**
Giving a new account the admin's whole known_hosts hands it a
map of every host the admin uses. `ssh -G -F CONFIG ALIAS`
resolves an alias to its real hostname and port, and
`ssh-keygen -F HOST -f FILE` finds that host's lines, even
hashed ones (HashKnownHosts), which grep cannot. Check: a test
with two hashed hosts; only one may arrive.
Also: a sed `s#...#...#` breaks when the pattern holds `#`; a
break test that "passes" may simply not have broken anything.
Confirm the break was applied (grep it) before trusting it.

## Lesson: tmux sessions are per user (#8)
tmux keeps its socket in /tmp/tmux-UID/ (mode 700). After Claude
moved to its own user, `tmux attach` from the human's account found
no session. Fix: `sudo -iu CLAUDEUSER tmux a`. Better than opening
the socket to other users: sudo asks, logs, and keeps the boundary.
Also: check a process's owner (`ps -o user=`) before calling it a
duplicate; a second "Claude" may be the human's own session.

## Lesson: default dotfiles install only when missing
Templates for a new account (claude-user `templates/home/`)
are copied only if the file is absent. A re-run (`--refresh`)
then never wipes edits made in the account since. Test both:
fresh account = template verbatim (`cmp`); edited file kept.

## Lesson: minimal images lack "standard" tools
CI's almalinux:10 image has no `cmp` (diffutils), so a test that
used it failed there but passed on Debian and on this server.
- Compare bytes with `cksum` (coreutils, always present).
- Before using a tool in a container test, run
  `command -v TOOL` in the bare image.

## Lesson: a scratch copy needs its siblings too (#103)
Tests of a scratch copy of comms-app failed 10 checks: the
server imports `../agent-firewall`, which the copy lacked, so it
never started. Not the change's fault.
- Before trusting a red run from a copy, start the program by
  hand once and read the first error.
- Link sibling modules next to the copy (`ln -s`), or copy the
  whole tree.

## Lesson: a copied login can lock out the original (#68)
To isolate a test Claude, I gave it a throwaway HOME with a copy
of the login file. During the run Claude refreshed the login, so
the copy held the new token, and the original's refresh token may
no longer work (rotation). Next real start: "logged out".
- When you copy credentials, compare them after the run (cksum)
  and copy a changed one back (write to .new, chmod 600, mv).
- Test it: a fake claude that rewrites the file.

## Lesson: reactions do not change updated_at (#105)
A reaction on a GitHub comment leaves its `updated_at` as it was
(checked: reaction 21:33Z, comment still 21:27Z). Any poller that
asks "what changed since T" never sees reactions.
- Read the `reactions` counts in the comment list instead, store
  them, and fetch details only when a count you care about rises.
- Also: a fake gh in tests must parse paths the way the real API
  lays them out; my fake read the wrong path part and the test
  failed for the fake's bug, not the code's. Check the fake first.

## Lesson: inspect a distro package without installing it (#89)
- `dnf download --destdir DIR PKG` (no root), `rpm -K` for the
  signature, `rpm -qp --scripts` and `--changelog` for install
  scripts and CVE history, `rpm2cpio | cpio -idm` to read the
  default config and man page.
- The unpacked binary can even check your config
  (`dnsmasq --test -C FILE`); point `LD_LIBRARY_PATH` at an
  unpacked library RPM if one is missing.
- Gotcha: when moving a service to a new address, pin the OLD
  address in its local config first. Otherwise any restart
  before the network change makes it fail to bind.

## Lesson 92: a crash-loop guard must not count reboots
- The work watchdog stops after 3 starts in an hour. On
  2026-12-09 two reboots (one planned, one unclean) plus one
  planned restart tripped it: a false alarm.
- Fix: the first start after a boot (`btime` in /proc/stat,
  see proc(5)) is tagged `boot` and not counted.
- Check the cause before "fixing" a loop: `last -x reboot`,
  `journalctl --list-boots`. Low PIDs in the log hint at a boot.
- Gotcha: `ls | head` hides entries; use `ls -A` alone when
  asking "does X exist?".

## Lesson: finish edits before tools/ship (#99)
- tools/ship hashes the files at --plan and again before the push;
  any edit in between aborts: "files changed while shipping".
- Edit, test, then ship; wait for the push line before touching
  repo files again. Scratchpad files are safe to edit.

## Lesson: say what breaks, in the approval screen (#8)
- A root plan that changes networking can cut the user off. Put
  the consequence (what, why, what to do) where they must read it:
  right above "Type yes", and repeat it after the run.

## Lesson: approve the bytes, not the path (#106)
A "yes" to `sh /path/x.sh` approves a command text; the file
behind the path can change after the yes. When root runs a file
that a less-trusted user can edit, copy it first, check its hash,
and run the copy (gsu v9 `gsu-file`). Same for records: post the
root-owned copy, not the one the actor can edit.
Check: change the file after "yes"; the pinned copy must still run
(test 42 in test_claude_sudo_window.sh).

- **Lesson (2026-12-09): `pgrep -f` matches itself.** A wait loop
  `while pgrep -f "tools/ship"; do sleep 10; done` run via `bash -c`
  never ends: the loop's own shell has "tools/ship" in its command
  line. Use a bracket pattern (`pgrep -f "[t]ools/ship"`) or match
  the process name with `pgrep -x`. Check: run the loop with nothing
  else running; it must exit at once.

- **Lesson (2026-12-09): page tests cannot call private JS.**
  App code wrapped in `(function(){ ... })()` keeps its helpers
  private, so a browser test's `page.evaluate("tm(...)")` fails
  with "tm is not defined". Test what the user sees instead: read
  the rendered text (`#comments small`). Check: the test fails
  when the helper's output changes, not when it is renamed.

- **Lesson (2026-12-09): "tested" means a test file exists.**
  I told the user a role was "built and tested (containers)" from
  memory; no test existed. Before writing "tested", name the test
  file and its last result. Writing the test then found a real
  edge (empty key file is refused, not skipped). Check: grep the
  CI workflow for the job before claiming CI covers it.
- **Lesson (2026-12-09): run a service's code with its env.**
  To check #80 by hand I ran the server module with only the
  unit's `Environment=`; its `EnvironmentFile=` was missed, so
  COMMS_REPO was empty and the output silently said "(none)".
  Check both: `systemctl --user show UNIT -p Environment -p
  EnvironmentFiles`, then `set -a; . FILE; set +a` first. An
  empty result from a live check is a reason to doubt the check.

## Lesson (2026-12-09): cut the oldest, not the newest (#80)
- A chat hand-over went oldest-first into a reader that shows
  only the first 6000 chars, so the user's LAST message (the
  one that matters) was lost.
- When text must fit a limit, keep the newest part and say what
  was cut ("N older turns cut"). Test with a long input.

## Lesson (2026-12-09): shellcheck the tests too (#97)
- Local tests passed, but CI failed: shellcheck flagged
  unquoted "$G" paths in a new test block. CI checks the
  tests/ folder, my local run only checked the script.
- Before shipping, run shellcheck on every changed .sh file,
  tests included. Quote every path variable, even in tests.

## Lesson (2026-12-09): a break test that still passes is a clue (#102)
- I removed a safety check to prove a test catches it. The
  tests still passed: a second guard (the item key) did the
  same job, so the check looked useless.
- Digging in showed the key alone had a gap (edit v1 -> v2
  -> v1 -> v2 dropped the last edit). Fix: make each guard
  cover its own case, then re-run the break test until it fails.

## Lesson (2026-12-09): `pgrep -f` can find itself (#99)
- A wait loop `while pgrep -f 'tools/ship'` never ended: the
  loop's own shell has 'tools/ship' in its command line, so
  pgrep always found a match.
- Fix: wait on the PID (`ps -p PID`), or use the bracket trick
  `pgrep -f '[t]ools/ship'` (the pattern no longer matches
  its own text). Check: run it once when nothing is running;
  it must print nothing.

**Lesson: subagents inherit the main model (#116).**
- A subagent with no `model` runs on the chat's model. Here that
  meant 109 small web-fetch jobs, each about 55k tokens, all on
  Opus. /usage put subagents at 58% of the day.
- Fix: `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` in settings.json `env`
  sets the default (Explore and Plan keep their own). A skill can
  run as its own cheaper subagent with `model:` plus
  `context: fork` in its frontmatter.
  Source: code.claude.com/docs/en/sub-agents and /skills.
- Check: the next /usage; the subagent share should drop.

## Lesson: check what is installed before automating it (#107)
The plan was "install Claude Code for the new account". `rpm -q
claude-code` showed it was already installed for all users
(/usr/bin/claude), so the real work was only the first-run
screens. Check the current state first; it can shrink the job.

## Lesson: counting processes by name counts helpers too
The start hook warned "2 Claude sessions running". The second pid
started after the session and was gone seconds later: a helper
child of the same Claude. Counting by process name alone counts
children too; skip a process whose parent has the same name.
Check a warning (`ps -o pid,ppid,etime`) before acting on it.

## Lesson: cite from your own notes, not memory (#72)
Writing decision 0036 I gave the docs page from memory
(/settings). The plan page had recorded the real one (/env-vars).
Before citing, grep the wiki for the claim: an earlier session
may have checked it already.

## Lesson: stamp an event when it happened, not when seen (#118)
The chat showed a night of updates all at "12:23", the user's
refresh time. The server stamped each update when the page next
polled, and a phone tab in the background does not poll. Use the
time stored with the event (DB `closed_at`, outbox `created`); if
none is kept, say "seen HH:MM" so nobody reads it as the real time.

## Lesson: an alarm must know what was planned (#99)
The sudo audit alerted on /etc/group after a plan that said
`groupadd`. Correct change, false alarm. False alarms train people
to ignore alarms. Fix: compare the change with the approved plan
(the command that ran is a known editor of that file) and alert
only on what the plan does not explain. Keep the rule narrow:
`sh -c ...` and sudoers never count as explained.

## Lesson: test data copied from a real log carries real names (#99)
I built a test case from the real audit log and kept a real login
name in it. The privacy review before push caught it.
- Reuse the *shape* of real data, never its values: swap names,
  hosts and IPs for placeholders (USER1, 203.0.113.5) while copying.
- Check: the ship privacy review, or grep the test for the names
  in `getent passwd`.

## Lesson: grep the tests before rewording a message (#119)
I reworded an audit reason while fixing a screen message. A
CI-only test grepped for the old words and failed.
- Before changing any printed text: `grep -rn 'old words' tests/`.
- Tests that need root or systemd run only in CI, so a local pass
  does not cover them. Change only the text the user asked about.

## Lesson: Ansible `ternary` runs both branches (#68)
`cond | ternary(a, lookup('file', f))` reads the file even when
cond picks `a`, so it fails where the file does not exist (CI).
- Use Jinja `{{ a if cond else lookup(...) }}`: only the chosen
  branch runs.
- Check: a test with the file missing (test 6b).

## Lesson: folded YAML keeps newlines on deeper lines (#68)
In a `>` block, a line indented more than the first keeps its
newline. My authorized_keys line was split in two.
- Build long one-line values in `set_fact`, then use a one-line
  `content: "{{ ... }}\n"`.
- Check: `wc -l` the written file in the test.

## Lesson: show the tap first, post after (#101)
Buttons that wait for the server feel slow (~2 s on a phone).
- Change the screen at once (hide buttons, show a gray
  "sending..." copy), then post; on failure undo and keep text.
- Check: a browser test reads the page right after the click,
  before the post can return.

## Lesson: test size limits with noise (#120)
A plain test image compresses to a few KB, so the "too big,
shrink it" code never runs.
- Use random pixels: they do not compress, so a 1600 px PNG is
  ~7.7 MB and the fallback (JPEG, smaller) must kick in.
- Check the type and size the page will send, not just that a
  preview appeared.

## Lesson: a pipe hides the exit code
`tools/ship ... | tail` reported exit 0 although CI failed: a
pipe returns the LAST command's status (tail), not ship's.
- Write to a log file, then `echo exit=$?`, or use
  `set -o pipefail`.
- Check: read the status lines, not just the exit code.
Source: `help set` (pipefail) on this server.

## Lesson: a strict CSP blocks your own images (#120)
`default-src 'none'` with no `img-src` blocks blob: and data:
images too, even ones the page made itself. The image just
fails (onerror); no JS error, no console hint in tests.
- Add only what is needed: `img-src blob: data:`, in BOTH the
  header and the meta tag (the browser applies both).
- Unit tests that pass a fake browser never see this; only a
  real browser test did.
Source: developer.mozilla.org/en-US/docs/Web/HTTP/Reference/
Headers/Content-Security-Policy/img-src

## Lesson: a browser test must check the API reply (#122)
The #122 test clicked a reaction on a fake comment that had
no id. The server answered 400, nothing reloaded, and the
test timed out far away with no hint why.
- Wrap the click in `page.expect_response(...)` and fail on a
  status other than 200: the error then names the real cause.
- Fake data must be as complete as real data (ids included).
Source: playwright.dev/python/docs/api/class-page
(expect_response); CI run on 7eaa9e5.

## Lesson: a timer can break a "tree unchanged" check
tools/ship refuses to push when files change while it runs.
The hourly usage timer rewrites wiki/usage.md and its chart,
so a ship running across the hour fails (seen 2026-12-10:
timer 15:01:21, ship failed 15:01:31).
- Not a bug: the guard works. Rerun `tools/ship --plan`.
- Expect the usage files in the next ship's file list.
Source: `systemctl --user list-timers`; tools/ship line ~303.

## Lesson: decide on state, not on "is it new?"
`board news` moved #68 #107 #121 to Now for
comments I had already answered (2026-12-10).
Why they came back again is still unknown.
- Fix: before acting, check the current state
  (is a [claude] reply after the comment?), not
  only the seen-list.
- A seen-list can be lost or rolled back. A state
  check still gives the right answer if it is.
Source: tools/board replied_after; test 45.

## Lesson: same flag, every subcommand

`secretary say` took `-F FILE`, but `secretary done` did not: it
posted the text "-F /path/to/file" as the reply. When one
subcommand of a tool accepts a flag, users (and I) expect its
siblings to accept it too. Fix: `done` and `defer` now read
`-F FILE`; a test posts from a file and checks the posted text.

## Lesson: a strict CSP also binds your browser tests
The app's Content-Security-Policy has `style-src 'self'`, so
Playwright's `add_style_tag` (an inline `<style>`) was blocked
in CI and the test silently lost its tall messages. Fix: change
the page's own stylesheet through CSSOM
(`document.styleSheets[0].insertRule(...)`), which CSP allows.

## Lesson: reset per-view state on every fresh open
The thread view kept its paging state (MORE) when the same issue
was reopened. Swapping in "loading..." clamped the scroll to 0,
the scroll-to-top handler fired, and all messages loaded at
once. State tied to "what is on screen" must reset when the
screen is rebuilt, not only when the id changes.

## Lesson: a dry run's diff is output too
`ansible-playbook --check --diff` prints the old and new content
of every file it would change. In a public repo's CI log that
means authorized_keys lines, with the builder's address in
`from=`. The first dry run changed nothing, so it printed nothing:
the leak was waiting for the first real change. Fix: the CI
wrapper runs `--check` only; a test fails if `--diff` comes back.
Before any job logs in public, ask "what does each flag print?"

## Lesson: measure at the moment the code does
A "keep the reader's place" test failed although the app was
right: the test saved the scroll position before scrolling to
the top, but the app saves it when the top is reached. A test
must capture the same moment as the code it checks, or it
compares two different things. (#124, 2026-12-10)

## Lesson: "read" state lives where the reader is (#127)
The server cannot know what the phone has seen. Send a
version marker (id of Claude's newest comment) and let the
client store "seen = that id" when the issue is opened.
A new comment changes the id, so the dot comes back by itself.
No server state, no sync, and the user's own replies do not
count as "new".

## Lesson: a reused variable name can silently stop a cursor
The secretary saved its "read up to here" time under `key`,
and a loop further down reused `key` for each comment. The
time was saved under the wrong name, so the mark never moved.
That hid nothing at first. Once 100+ comments piled up after
the stuck mark, the API's first page (100) was full and new
user replies were lost for 20 minutes. Two fixes: a distinct
name, and read every page (`gh api --paginate --slurp`).
Test both by putting each bug back (mutation): each one must
make a test fail. (2026-12-10)

## Lesson: mutate a copy, never the live tool
I mutation-tested tools/secretary in place. Its 2-minute timer
ran the broken copy during those seconds and queued a bogus
item. A file that a timer or service runs is production: copy
it, point the test at the copy (here: `S=` in the test), and
break only the copy. (2026-12-10)

## Lesson: Playwright click scrolls first
`page.click()` scrolls the target into
view before clicking. A test that sets
scrollTop, clicks, then checks scrollTop
measures the click, not the app. Record
the value the app saw (e.g. in a fetch
wrapper) and compare with that.
Also: a failure message that calls
`page.evaluate("[A,B]")` on page-local
names can throw and hide the real
error;
read only `window.*` there.

## Lesson: Ansible groups go under children

In a YAML inventory, a group placed next to `hosts:`/`vars:` under
`all` is ignored with only a warning ("Skipping unexpected key").
Put groups under `all: children:`. Check with
`ansible-playbook -i INV site.yml --list-hosts`: each play must list
the hosts you expect, not `hosts (0)`.

## Lesson: ask "why" until you hit a design gap

A bug fix that only removes the symptom leaves its siblings.
For each bug, ask why 5 times, plus: why did tests miss it,
and why did nobody notice? The secretary mark bug had two
causes (name reuse, no paging) and a missing alarm; the first
"why" only found one. Template: `wiki/rca/README.md`; ship
refuses a fix without an `RCA:` line.

## Lesson: include_role hides the role's defaults

`roles:` and `import_role` expose a role's defaults to the
play; `include_role` does not, unless `public: true` (see
`ansible-doc include_role`). A later role that reads them gets
"undefined", and `| d("")` turns that into a quiet empty
string. Check: a stub test that asserts the values arrive.

## Lesson: check every item before writing any
When one request writes several things (5 pictures, 5 commits),
check all of them first, then write. Checking inside the write
loop leaves half the batch stored when item 3 is bad, and the
user's retry stores items 1-2 twice. Test it: send good+bad and
assert nothing was stored. (#120, `save_picture` in comms-app.)

## Lesson: a read-then-write job needs a lock
- What: secretary relay reads unsent replies, posts, then marks
  them sent. Two runs at once posted one reply twice (RCA 0003).
- Why: any job a timer AND a human can start will overlap
  some day. "Read, act, mark" is safe only for one runner.
- Check: start two copies with a slow step; count the effects.
- Fix: `fcntl.flock` (or `flock(1)` in shell); the kernel
  drops it when the process dies, so no stale lock files.

## Lesson: a unit with StandardOutput=null hides daemon errors
`StandardError=` defaults to `inherit` (systemd.exec(5)), so it
copies stdout. rsyslog's unit sets `StandardOutput=null`, and a
failed start showed only "status=1/FAILURE" with no reason. To see
the error, run the daemon in the foreground with a timeout:
`timeout 5 rsyslogd -n -iNONE`. Also: a CI-only failure needs
diagnostics in the CI log before you guess at a fix.

## Lesson: don't edit the repo while a ship runs
A ship copies files over several minutes. I indexed a new plan
in wiki/README.md mid-ship: the README went out, the plan page
did not, and public CI failed on a broken link. Local checks
passed (both files were on disk). Rule: while a ship runs, edit
only scratch copies (or files the ship already pushed), and
ship them next.

## Lesson: privileged containers still meet host MAC
`--privileged` drops docker's own AppArmor profile, but a host
profile that attaches by path (Ubuntu's rsyslogd) still
applies to the same binary inside the container. "Permission
denied" for root on a 0644 file means a MAC layer: check
`dmesg | grep DENIED` on the host. See RCA 0004.


## Lesson: GitHub "issue fields" live on the repo, not the Project
A field added as an issue field shows up in the Project
with `isIssueField: true` and an empty option list, so it
looks unconfigured. The real field and its options are on
the repo (GraphQL `repository.issueFields`); values come in
REST issue objects as `issue_field_values`. Check where a
field is defined before "fixing" it. See
plans/priority-field.md.

## Lesson: keep a sortable time next to every display label
Chat updates carried only a label ("19:32 CST"). After a
reload, turns and updates could not be put back in order,
so all updates piled up at the end and hid the chat (#136).
Store a sortable key (epoch `ts`) with anything shown in a
timeline; the label is for people, the key is for code.
For old rows without it, derive a best guess once.

## Lesson: give a read-only helper the data, not just the rule (#135)
The receptionist said "I have not checked #118". A prompt rule
("check first") helps, but it can only check files it has. The
fix that matters: the server puts the comments of every #N named
in the chat into its files. Test both: the rule text and the data.

## Lesson: `$(` inside a double-quoted test pattern runs a command (#132)
- Bug: a check had `*"$(\"cstat\").textContent="*` inside
  `eval`. The shell ran a command named `cstat` (error, empty
  result), so the pattern shrank to `*.textContent=*` and the
  check still passed for a wrong page.
- Fix: escape it, `\$(`. Check: a mutant (wrong id) must fail.
- Habit: treat any "command not found" in test output as a bug,
  even when every check passes.

## Lesson: a status line from tool descriptions needs a fallback (#132)
- The status hook used each Bash call's `description`. Calls
  without one kept the OLD line, so the app showed stale work.
- Fix: no description -> "Running a command". And always give
  Bash calls a description (it is the status the user sees).

## Lesson: run `board verify` right after a ship (#130)
- `board focus N` moves every other Now card to Next. Shipped
  cards still in Now were bumped there and lost their QA date.
- Habit: when a ship's CI is green, `tools/board verify N`
  at once, before focusing the next card.

## Lesson: alarm on a value that must keep moving (#130)
- A mark that should advance every run (RCA 0001) failed
  silently: the queue just looked quiet.
- Pattern: compare it with the clock (age > a few run
  intervals) and show the count in the status line. Cheap,
  local, and catches "stuck" even when nothing new arrives.

## Lesson: CI "cancelled" can be a timeout, not a failure
- The sudo-window job showed "cancelled" on 79bd698, but
  its log ended "passed 58, failed 0": it hit its 10 min
  `timeout-minutes`. Runs had grown from 7 to 10 min.
- Check: job start/end time vs its limit, and the last
  log lines. Fix: about 2x headroom, with a comment that
  says why next to the number.

## Lesson: check a size limit where the file is made (#107)
- gsu refused plan 71: the essence pack was 35 MB, over
  the 10 MB gsu-file limit. Nothing ran (all-or-nothing).
- Cause: the pack script did not know the limit; only
  the user's run found it.
- Fix: the script compresses (xz -6, 35 MB -> 1.3 MB;
  the 4 runs repeat the same skills) and exits 1 over
  MAX_BYTES. Pick xz level by memory (`man xz` table):
  -9 needs 674 MiB, too much for this server.

## Lesson: `date -u -d yesterday` is UTC's yesterday (#139)
- `-u` applies to the whole date, so
  "yesterday 12:00" is read in UTC.
  After 18:00 CST that is already
  local today.
- Make the local time first, then
  print it in UTC:
  `date -u -d "@$(date -d X +%s)"`.
- Test day boundaries late in the
  evening; that is when UTC and local
  days differ.

## Lesson: "" passes every "in" test (#107)
- `"" in s` is True for every string,
  and `set("") <= x` for every set.
- shlex yields "" for a quoted empty
  arg; `tok[0]` then crashes.
- Handle the empty case first, before
  any `tok[0]` or subset check.
- Test with `grep ""` style input.

## Lesson: one side rule (#140)
- The "[claude]" side check ran on
  comments but not on issue bodies.
- My issue bodies start with the ask
  marker, so startswith failed.
- One helper (is_claude) strips
  markers first; all checks use it.
- Test both owners of each text kind:
  body by me, body by the user.

## Lesson: re-apply work onto a moved base (#132)
- The work copy was older than live
  (#140 and #139 shipped since). A whole
  file copy would have undone them.
- Diff work copy vs live, sort hunks:
  mine vs "live is newer". Copy whole
  files only where live had no edits.
- Spliced tests landed after a cleanup
  line (`rm -r` of their fixtures) and
  failed. Anchor inserts on the setup,
  not on the next test; run the suite.

## Lesson: guard and act on one snapshot (RCA 0005)
- tools/ship checked "no edits",
  then the push re-read the folder.
- Edits in that gap got pushed
  unchecked; files added later
  were left out (CI: broken link).
- Fix: hash and copy the same
  bytes into a snapshot; check
  and push the snapshot.
- General: never check one read
  and act on another (TOCTOU:
  time of check vs time of use).

## Lesson: a partial source looks like a default value (#141)
- The list read status from a file
  with only the active columns. Other
  cards got no status and showed as
  "Backlog": a real-looking default,
  so no error anywhere.
- Before using a data source, check
  what it does NOT hold. Make a
  missing key visible, not a default.
- Test with every value (each column),
  not only the common ones.

## Lesson: one narrow right makes the audit simple (#107)
- claude's only sudo right is "run as
  claude2". So every sudo record with
  claude's uid must match a logged
  step; no need to parse the target.
- Check which logs you can read first:
  the journal was closed to claude,
  the audit log (auditread) was not.
- Error exit codes must differ from
  "found a problem" (2 vs 1), or a
  broken audit looks like a finding.

## Lesson: fetch through the polite reader (#107)
- Quick curl tests skip robots.txt,
  the rate gap and the block stop.
  Use `web get`; it has all three.
- A bot check (HTTP 202 challenge)
  is a "no". Do not dodge it.
- Built-in web search refuses
  reddit.com; to find threads, use
  a search API or links from the
  user.

## Lesson: copy sibling modules into work copies (#142)
- comms-app imports agent_firewall
  from ../agent-firewall. A work copy
  without it failed 215 tests with
  ModuleNotFoundError.
- Copy the sibling too, but do not
  ship it back.

## Lesson: ACL traverse opens more than one dir (#132)
- To let claude read one claude2 dir,
  claude needs x on every parent.
- x on a home dir exposes every
  world-readable file below it, if
  the name is known.
- Check first: find ~ -perm -o=r.

## Lesson: wait for empty divs (#142)
- Playwright wait_for() waits until
  the element is visible.
- An empty div has no size, so it
  never counts as visible: 30 s
  timeout.
- For a container that may be empty,
  use wait_for(state="attached").

## Lesson: pull-down = reload (#133)
- On a phone, pull-to-refresh
  reloads the whole page. It never
  clicks your refresh button.
- Detect it with
  performance.getEntriesByType(
  "navigation")[0].type=="reload"
  and run the same code path.
- Check: CI screenshot test calls
  page.reload() and expects the
  drop animation.


## Lesson: rename, not move (#141)
- To merge board columns, rename the
  surviving option (same ID); do not
  add a new one and move the cards.
  Its cards follow with zero writes.
- `updateProjectV2Field` replaces the
  whole option list: send every option
  with its `id`, or cards on a dropped
  or re-created option lose status.
- Back up all statuses to a file first
  (`gh project item-list --format
  json`), then compare counts after.
- Keep old names as aliases in code
  (Next, Inbox -> Queued), so notes
  and stale snapshots still work.

## Lesson: one command per switch (#132)
- Two views of "what Claude is on"
  (status line, Now card) drift when
  set by two commands. Make one
  command set both.
- When a command gains a side effect
  (tools/doing now moves cards), grep
  every test that runs it. Give those
  tests a fake (BOARD_CMD), or they
  touch the live board.
- A temporary move (focus) should
  remember where the card came from
  and put it back.

## Lesson: one suite at a time (#149)
The comms-app tests bind a fixed port
(18089). I ran them in a work copy
while a ship ran the same suite. Both
fought for the port; the ship saw
"000" (no reply) and stopped before
the push.
- Rule: while a ship runs, edit and
  read, but run no port-bound tests.
- Check: ship log says "NOT pushed";
  rerun the ship alone.

## Lesson: anchor substring checks (#133)
A test looked for `c++<5` in app.js.
The mutant `c++<50` still contained
it, so the mutant lived.
- Rule: end the expected text at a
  delimiter, e.g. `c++<5)`.
- Check: mutate a number to a longer
  one; the test must fail.

## Lesson: merge an old work copy (#149)
w149 was copied before a ship changed
the same files. Copying it back would
have undone #132 #142 #150.
- Rule: diff work copy vs its base and
  vs live; carry only your own hunks.
- Check: `diff -rq` work copy vs live;
  every differing file is explained.

## Lesson: side effects reach the UI (#143)
A picture as a comment would mark a
brand-new issue as "not new" (#149
counts comments). Pictures go in the
issue body instead.
- Rule: before adding a write, grep
  what reads that field (comments,
  labels) elsewhere.
- Check: a test asserts no extra
  write (no /comments call).

## Lesson: a test for empty elements (#133)
CI has no Claude status, so its line
has zero height and is not animated.
The test expected it to animate.
- Rule: a UI test skips elements the
  code skips on purpose.
- Check: run the screenshot job with
  and without that data.

## Lesson: exit inside eval (#143)
`check` runs its test with eval in the
suite's own shell. `exit 1` in a loop
there ended the WHOLE suite: no FAIL
line, later tests skipped.
- Rule: wrap loops that exit in a
  subshell: `(for ...; done)`.
- Check: mutate; the suite must print
  FAIL and still reach "passed N".

## Lesson: no edits while shipping (#138)
I copied #138 files in during a ship.
Ship re-checks files only once, just
before the upload. My edits came
after that check, so they were
silently left out: CI went green,
but #138 was not in the push.
- Rule: prepare in a work copy; copy
  live only after the ship exits.
- Check: after a ship, grep the public
  repo for one changed line.

## Lesson: check the clock first
The usage timer broke two ships
("files changed while shipping").
Now tools/ship asks systemd first:
a watched timer due in 15 min ->
refuse before the tests and say how
long to wait. --plan only warns.
- `systemctl --user list-timers`
  `-o json` gives "next" in micro-
  seconds since 1970: no date parse.
- Tests use a fake systemctl (env
  SYSTEMCTL), never real timers.
Source: systemctl(1) --output;
tests/test_ship.sh T1-T4.

## Lesson: run CI's checks, not a copy (#156)
Ship10 passed every local test, then
failed in CI: shellcheck flagged an
unquoted "$ROOT" (SC2086). Local runs
never called shellcheck.
- Fix: ship reads the
  `run: shellcheck` lines from the
  workflow files and
  runs those exact lines first.
- Why read, not copy: a copied list
  drifts when CI changes; reading the
  source of truth cannot.
- Check: a fake shellcheck that fails
  on a marker; mutants for the gate,
  the --version skip, the .sh-only
  rule and the not-installed note.
- Gotcha: same lines, other version.
  Here 0.10 (distro), CI 0.11: 0.10
  flagged old files CI passes. So
  block only on findings in files
  this ship changes (`-f gcc`, one
  finding per line); others = note.
- Gotcha: a comment that starts
  `# shellcheck` is read as a
  directive (SC1073). The new gate
  caught this in its own test.

## Lesson: CI has no SSH config (#68)
The dry run failed at Gathering
Facts: "vps2" is an alias from my
~/.ssh/config; the CI runner has none.
- CI inventory: real address in
  `ansible_host`, kept in a secret.
- Public CI logs: mask every address
  (`::add-mask::`) before ansible
  can print one.
- Check: a fake-ansible test feeds an
  inventory and asserts each mask.
- Gotcha: GitHub sets GITHUB_ACTIONS
  =true on the runner, so an "outside
  CI" test case must clear it
  (`GITHUB_ACTIONS='' cmd`). Run tests
  locally with it set too.

## Lesson: "already on" must compare content (#138)
The ssh script said "Already on" when
its file existed, so a newer setting
(grace 30 -> 60) never applied, and
the run still looked fine.
- Idempotent check: compare the file's
  content with what you would write,
  not just that the file exists.
- An update gets the same trial as a
  first run; on failure the OLD file
  comes back (kept as a .prev copy).
- Check: a test writes an old file and
  asserts update, restore, confirm.
- Gotcha: `cmp` is not in minimal
  images (diffutils); compare with
  "$(cat a)" = "$(cat b)".

## Lesson: a guard test can pin dead code (#163)
Test D4 checked "no control characters
in the CSS" AND that the sun icon
escape was there. Removing the switch
broke D4, though the guard still held.
- When a feature goes, keep the guard
  part of its tests; drop the "is it
  there" part.
- Mutation-test the new tests: 6 of 6
  broken variants failed a test here.

## Lesson: local web UIs are attack surface (#52)
Two of four open-source agents had
critical advisories in a local web
server: any website the user opened
could reach it (XSS, WebSocket hijack,
unauthenticated command execution).
- Check: what does the tool listen on?
  `ss -ltnp` after starting it.
- Want: 127.0.0.1 only, with a token.
- comms-app already refuses to bind
  0.0.0.0 (serve-comms-app.py).

## Lesson: pgrep -f finds its own loop (#52)
A wait loop on `pgrep -f 'tools/ship'`
never ended: the waiting shell's own
command line contains "tools/ship".
- Fix: `pgrep -f '[t]ools/ship'`: the
  pattern no longer matches itself.
- Or wait on a PID or a lock file.

## Lesson: one binary, many names (#107)
"2 Claude sessions running" was false:
- `grep` in Claude Code's Bash tool is
  the claude binary run as ugrep: same
  /proc/PID/comm ("claude").
- claude2's test run is another user.
- Fix: also check argv[0] (first word
  of /proc/PID/cmdline) and the Uid:
  line of /proc/PID/status.
- See: `tr '\0' ' ' </proc/N/cmdline`

## Lesson: issue fields in GraphQL (#145)
The Priority issue field is readable
in the board's own GraphQL query:
- `issueFieldValues(first:10){nodes{`
  `...on IssueFieldSingleSelectValue`
  `{name field{...on`
  `IssueFieldSingleSelect{name}}}}}`
- It is a union: ask per value type.
- Find such fields by introspection:
  `{__type(name:"Issue")`
  `{fields{name}}}`
- Cost: extra connections add points;
  fetch them only where needed (list).

## Lesson: grep tests miss JS syntax (#145)
An edit left `var function f()` in
app.js; all 258 string tests passed.
- No node here: the only JS parse is
  CI's browser run (pageerror = fail).
- Read the edited lines back, not only
  the test summary.
- Restart the live app only after CI
  is green, not right after the ship.

## Lesson: fixed test ports collide (#146)
A ship failed with "out: 000" on all
server checks: my scratch copy of the
same suite ran at the same time on the
same fixed port (18089). Two runs, one
port: one server dies, the other run
sees no server.
- "000" from curl = nothing listening.
- Never run a suite while ship runs
  its tests, even from a copy.
- Fix later: pick a free port per run.

## Lesson: a // comment eats the rest of the line (#144)
In embedded JS written as long lines,
a `// note` mid-line comments out all
code after it, closing braces too.
String-match tests still pass; only a
real parser (CI screenshots) sees it.
- Put `// note` only at the line end,
  or use `/* note */`.
- Test that key code starts its own
  line after a comment.

## Lesson: pgrep -f finds itself (#146)
`pgrep -f tools/ship || run-tests`
never ran the tests: the shell that
runs this line has "tools/ship" in
its own command line, so pgrep
always matched it.
Check: `ps -eo pid,args | grep
'[t]ools/ship'` (the [t] stops grep
matching itself) and look at what
matched before trusting it.

## Lesson: SessionStart fires on compact
SessionStart runs at startup, resume,
clear, compact and fork. A "show once,
then archive" hook must check the
stdin "source" field, or a compaction
eats what was meant for the next
session (RCA 0009).
Check: hook output in the transcript
says "SessionStart:compact".

## Lesson: this checkout has no .git
tools/ship diffs local files against
GitHub by blob hash ("no git needed").
A missing .git is normal here, not
data loss. Use `tools/ship --plan`
to see changes.

## Lesson: sticky footer needs a full-height page
`position:sticky;bottom:0` pins only when the page is taller than the screen. On a short page the footer sits right under the content, and fixed buttons placed "above the footer" overlap it. Fix: make the page a flex column with `min-height:100dvh` and give the footer `margin-top:auto`. Caught only in the CI screenshot (#153), not by the string tests: look at the picture.

## Lesson: `VAR= OTHER=x` trips shellcheck SC1007
`export A= B=x` is legal, but shellcheck reads `A= B=x` as the common mistake "A = B" (SC1007). It only warns when something follows the empty assignment, so adding a variable after an old `A=` suddenly breaks the gate. Fix: write `A=''`, or put the empty one last. Check: `shellcheck FILE` is quiet.

## Lesson: no default on a "required" dispatch input (#68)
`required: true` plus `default:` means
`gh workflow run` without
`-f tags=...` silently uses the
default. A retry ran the wrong role
(claude_ro, all hosts) instead of
log_forward on vps2. Harmless (dry
run) but it wasted an approval.
Fix: drop the default, so a dispatch
without the input fails loudly. Check
the run's inputs in the log before
reporting a result.

## Lesson: test taps, not existence (#142)
A test that waits for `#help` passes
while a full-screen sheet covers it.
Playwright `click()` checks that the
element is on top (else it times
out), so click in the test, in each
state a user can be in (sheet open,
chat open), not just on page load.

## Lesson: --check never makes files (#68)
A dry run (`ansible-playbook
--check`) only reports "changed" for
a task that would create a file. Any
later task that reads that file then
fails on a fresh host. Register the
creating task; skip the readers when
`ansible_check_mode and x is changed`.
Test: a `--check` run on a fresh
container must pass and write nothing.

## Lesson: --check skips installs too (#68)
A dry run installs no packages, so
later tasks that need them fail:
service "not found", and Debian's apt
cannot even query without python3-apt.
Pattern: stat the binary first; in
check mode, when it is missing, print
"would install X" and skip the tasks
(a `when:` on include_role skips a
whole third-party role). Test the dry
run on a fresh image of each distro.

## Lesson: grade by effect, not by tool (#107)
The checker counted only Write/Edit
as "wrote a file". claude2 updated the
index with `sed -i`, so a correct run
scored as a miss. Check what changed,
whichever tool changed it. Test the
look-alikes too: `sed -n`, `cat`, a
path that is only in a heredoc body.

## Lesson: unhide replays CSS animation (#133)
A row hidden by search (display:none)
replays its animation when shown
again (CSS Animations L1, display).
Remove the animation class on
animationend, or typing in search
makes rows fall again.

## Lesson: fakes hide contract breaks (#138)
The gsu watcher's test used a fake secretary that accepted anything. When the real secretary started refusing the "gsu-fail" kind (#80), every test stayed green and the next failed gsu run was never reported. Keep one test that calls the real dependency with the exact arguments the caller sends.

## Lesson: delegate_to localhost runs on the CI container (#68)
A task with `delegate_to: localhost` runs on the Ansible controller, which in CI is the bare job container. Every tool such a task calls (here openssl for the cert signing) must be installed in that container, not just on the managed hosts. Check: grep the roles for `delegate_to: localhost`, list the commands they run, and compare with the workflow's install line. The dry run (`--check`) did not catch it because it skips the signing step.

## Lesson: pgrep -f matches its own shell (#161)
A wait loop `while pgrep -f 'tools/ship'; do ...` never ended: the shell running the loop has "tools/ship" in its own command line, so pgrep always found it. Put one letter in brackets, `pgrep -f '[t]ools/ship'`: the pattern still matches "tools/ship", but the shell's command line now contains "[t]ools/ship", which does not match. Gotcha: every parent shell whose command line holds the plain string still matches, so write the bracket form everywhere in that command. Check: run `pgrep -fa` while the target is not running; it must print nothing.

## Lesson: a check that never failed proves nothing (#169)
Two finds while building manage-wireguard-peers.sh. First, `wg-quick strip` looks like a config validator, but it accepted a deliberately broken key line (exit 0), and as non-root it re-runs itself through sudo (`auto_su`). So it is only a basic format check; say that in the code and docs instead of overselling it. Second, mutation testing (break the code on purpose, expect a test to fail) found a gap: changing the first free address from .3 to .2 passed every test, because .2 was always taken by the phone. A new test (remove the phone, then add someone) now catches it. Check: for every safety claim, make it fail once and watch the test go red.

## Lesson: one "Now" rule, two doors (#166)
`board focus` kept Now to one card, but `board move N Now` did not, and the Stop hook told me to use `move`. So three cards showed as "being worked". When two commands reach the same state, make the second one call the first (here `move` to Now calls `focus`) and point every instruction at the preferred door (`tools/doing`). Same for display: the step line repeated "#N" from my own command descriptions, which read as a second task. Strip it where the line is written, not where it is read.

## Lesson: the ask marker must be the last comment (#169)
I posted a question with `<!-- ask: ... -->`, then a short follow-up note. The note became the latest comment, so the app showed no buttons and `board move N "Waiting on user"` refused. Put every afterthought in the same comment as the question, or re-post the ask last.

## Lesson: the clipboard API needs HTTPS (#169)
The app's Copy button did nothing on the phone: `navigator.clipboard` exists only in a secure context (HTTPS or localhost; [MDN](https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/writeText)), and the app runs on plain http over the VPN. The CI test ran on localhost, where it works, so it never saw the bug. Pattern: for a browser API marked "secure context", test the http path too (remove the API in the test), and keep a fallback (`execCommand("copy")` on a selected textarea) plus a visible failure message.

## Lesson: "failed to resolve reference" can be the registry, not you (#166)
CI jobs failed with `docker: failed to resolve reference` on an image tag that exists (checked with the Docker Hub tags API). Several unrelated jobs failed at the same minute: a Docker Hub pull outage. Fix: `gh run rerun ID --failed`, not a code change; it took two re-runs. Check: if many jobs fail at one pull step at once, test the tag exists before touching code.

## Lesson: clear a sudo plan as soon as it has run (#169)
A plan that ran at 12:44 was still in `sudo-plans/`. Plans stack into one "yes", so the next grant would have re-run a 3-minute SSH trial alongside the new change. Before writing a new plan, list `sudo-plans/` and compare each file with the latest audit; move plans that ran to `sudo-plans-ran/`.

## Lesson: allowing pinch-zoom has two switches (#182)
`touch-action:pan-y` (used to keep sideways swipes for the app) also blocks pinch-zoom. Keywords combine: `pan-y pinch-zoom` keeps both ([MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/touch-action)). The second switch is `maximum-scale=1` in the viewport tag: iOS Safari ignores it for pinch since iOS 10, but Android Chrome obeys it ([West Wind](https://weblog.west-wind.com/posts/2023/Apr/17/Preventing-iOS-Textbox-Auto-Zooming-and-ViewPort-Sizing)), so a test on an iPhone can pass while Android users are stuck. To stop iOS zooming into text boxes, use 16px+ input text instead of capping zoom. The app keeps the cap only on the sketch page, which has its own zoom.

## Lesson: upload on attach needs a pending list with an expiry (#143)
Uploading a picture the moment it is attached makes "Create" fast, but it creates orphans: the user may remove the picture or never press Create. Pattern: the server records each upload as "pending" (name, time) in a small JSON file guarded by a lock; Create accepts only names that are pending, then drops them; x deletes only pending files (never one already used in an issue); anything pending for over a day is deleted on the next upload. The client keeps one promise per picture so Create can wait for uploads still running, and x waits for the upload to finish before deleting. Gotcha: GitHub's contents API needs the file's `sha` to delete it, so delete is a GET then a DELETE.

## Lesson: `> file` with a wrong path still creates the file (#167)
`awk ... > ~/.local/state/x/board-qa.tsv` with the wrong name made an empty new file even though the input copy failed, because the shell opens the redirect target before the command runs. Pattern: check the path first (`grep` the tool for its default, here `qa-watch.tsv`), chain with `&&` so a failed `cp` stops the rewrite, and keep a backup copy to compare before and after.

## Lesson: a mutant must hit the exact spot you mean (#107)
A text mutant that replaces the first match can change a different occurrence (help text instead of code) and "survive" for the wrong reason. Pattern: assert the search string occurs once (`s.count(x)==1`), or anchor it with surrounding code, before trusting a survived or killed result.

## Lesson: run the whole suite on a scratch copy, not just the new checks (#168)
Building in a scratch copy, only the new checks were in mind; the full suite caught three old traps: a `//` comment ending in `;` (breaks when lines join, #144), `wait_for_function` in Playwright (the app's CSP blocks eval, #120), and a renamed function an older check looked for. The scratch copy also needs its sibling modules (here a symlink to `agent-firewall`), or every check fails for an unrelated reason.

## Lesson: never hand-split a key; give the one-line copy (#169)
Splitting a 44-character WireGuard key over two lines to fit the phone width dropped a character, and the user would have typed a broken key. Pattern: secrets and keys always go on one line (the width rule bends for them), copied from the tool's own output, and checked against it (`echo -n "$K" | wc -c`, same as the source). Better still: the tool prints the whole block to type, so nothing is copied by hand.

## Lesson: a scroll-direction check needs a dead zone (#175)
Fingers and momentum scrolling make tiny back-and-forth moves, so a raw "up or down" flag flickers. Pattern (headroom.js "tolerance"): ignore moves under about 8 px and only then update the last position; at the very top, always count as "up".

## Lesson: a dedup can hide a state bug from the tests (#180)
A watch that never ended (`done` stuck at 0) still produced no repeat messages, because the message key deduplicates them, so a test that only counts messages passed. Pattern: also assert the state itself (here `runs.done = 1`), not only the visible output.

## Lesson: a hidden element measures 0 (#179)
Auto-growing a text box sets its height from `scrollHeight`; if the box is still hidden (dialog not open yet), that is 0, and the box would shrink to nothing. Pattern: reset to the CSS default first and only set a height when the measured value is above 0.

## overflow-x:hidden on html/body breaks position:sticky (#175)
**Lesson:** `overflow-x:hidden` on `html,body` turns body into its own scroll box, so a `position:sticky` child sticks to body, which never scrolls, and the "sticky" header scrolls away. String tests passed; only the real-browser CI test caught it. Fix: `overflow-x:clip`, which hides sideways overflow without making a scroll box ([MDN overflow](https://developer.mozilla.org/en-US/docs/Web/CSS/overflow)). Check: after scrolling, the header's `getBoundingClientRect().top` is 0.

## Test checks share one shell: do not reuse variable names (#182)
**Lesson:** the comms-app test runs every check with `eval` in one shell, so a new check that sets `S=...` overwrote the `$S` (server file path) that later checks read, and 14 unrelated checks failed. Pattern: when unrelated tests fail right after adding one, look for a shared name first; pick a fresh variable name (or wrap the check in a subshell).

## Scratch copies of a module need its sibling modules (#186)
**Lesson:** comms-app imports `../agent-firewall`, so a copy tested alone in the scratchpad failed 292 checks with `ModuleNotFoundError`. Copy into `mods/comms-app` and symlink `mods/agent-firewall` next to it. Check: the first test run passes the same count as the repo copy.

## A Stop hook that blocks on Queued cards also blocks while my own ship runs (#186)
**Lesson:** the queue rule assumes queued work can start, but a running `tools/ship` forbids repo edits, so the queued card cannot. Wait on the ship's PID (`timeout 540 tail --pid=$P -f /dev/null`) instead of stopping; a hook exemption is a possible later card.

## Test the real fixture, not the case you pictured (#186)
**Lesson:** "Now" rows were picked by group name, but a Now card that also needs the user is grouped "Needs you", so it never moved to the top. Local string tests passed; only CI's Playwright run against the fake data caught it. Pick rows by the field that means the thing (`status`), not by a derived label. Check: run the fake server and read `/api/list` before writing the test.

## A fake must refuse what the real tool refuses (#172)
**Lesson:** The L1 urgent reminder used "now" cut to the minute; the real `secretary remind` rejects past times, but the fake accepted everything, so tests passed while the live path would crash. Copy the real tool's input checks into the fake. Check: break the input (drop the +1 min) and the test must fail.

## A test not wired into a runner never runs (#172)
**Lesson:** `test_run_secretary.sh` and the agent-firewall tests existed, but neither CI nor `tools/ship-tests.conf` called them. Check: `grep -rn TESTNAME .github tools/ship-tests.conf` after adding any test.

## All tests failing means the setup, not the change (#189)
**Lesson:** A scratch copy of the comms app failed 293 of 308 tests: the server imports `../agent-firewall`, which the copy lacked. Run the server by hand to see the real error before reading test output. Check: start it once and read the traceback.

## A comment does not clear the Queued check (#175)
**Lesson:** The Stop hook blocks a WAITING stop while any card is in Queued; it reads the board, not comments. A card that only waits on a running ship belongs in Now (active pipeline work), or the wait should be spent on a check like `gh run watch ID --exit-status`. Also: the board keeps one card in Now, so moving a second card there sends the first back to Queued.

## A fake must match how it is called (#188)
**Lesson:** The ship test faked the status command as a shell script, but `tools/ship` runs it with `python3 -I`, so the fake never ran and 4 checks failed for the wrong reason. Write a fake in the language the caller uses, and check the fake actually ran (it writes a file) before trusting a pass or a fail.

## Root polling: share a file, not a sudo rule (#169)
**Lesson:** A job that needs root every minute (here `wg show`) should not get a NOPASSWD sudo rule when an audit checks every sudo line against a plan: the job lands in every audit as "not in the plan", and real alerts drown in false ones. Instead a root timer writes only the needed output to one file (mode 0640, group-readable, atomic mktemp + mv) and the unprivileged job reads it. Check: the reader runs with no sudo at all, and an audit after a sudo window lists nothing extra.

## Old lint blocks once you touch the file (#188 self-review)
**Lesson:** shellcheck findings in a file you did not change are "not blocking", but they block as soon as you edit that file for any reason. Before `tools/ship`, run `shellcheck` on every changed `.sh`, and word the commit honestly: "fix" asks for an RCA; lint cleanup takes `RCA: none lint only`. Three failed ships in one evening (timer wait, lint, RCA wording) all cost a full test run each.

## Moving the Now card out: run tools/doing next (#194)
**Lesson:** The board keeps one card in Now, and `tools/doing` is what puts it there. Moving the Now card to "Waiting on user" and then working on another card without `tools/doing` leaves Now empty while the status line still names a card. Check: after any move out of Now, the board snapshot shows exactly one Now card.

## A plan that ran leaves the queue (#169)
**Lesson:** gsu stacks every file in `sudo-plans/`, so a plan left there after a good run runs again with the next "yes". Here a non-idempotent step (adding a VPN peer) failed and stopped the rest. Move each plan to `sudo-plans-done/` as soon as its run log shows exit 0, and write steps that refuse a repeat (this one did: exit 2, nothing changed).

## Three ship failures, three different gates (#188)
**Lesson:** Ships 5-7 failed for unrelated reasons: a commit message with "fix" but no `RCA:` line, a ship run after edits without a fresh `tools/ship --plan`, and a GitHub 503 during the push. The common cause is mine: I started `tools/ship` without first running the same checks it runs. Habit: `tools/ship --plan`, then ship right away with no edits in between, with the `RCA:` line written from the start. A 503 is outside our control: retry once, and do not count it as a process failure.

## Check gsu-ask before handing the user commands (#107)
**Lesson:** Before writing "run these lines as your admin user", check if gsu-ask can run it. I built gsu-ask to spare the user from copying commands, then forgot it for the claude2 login.

## Never hold a DB write lock over a network call (#188)
Python's sqlite3 starts a write transaction at the first
INSERT/UPDATE and holds it until `commit()`. A GitHub call
inside that window makes every other writer wait, and after
the busy timeout (5 s) they crash "database is locked".
**Lesson:** commit before any slow call (network, subprocess).
Test it with a fake that tries `BEGIN IMMEDIATE` itself while
it is being called. Run the test twice: on a run with nothing
new, a commit elsewhere can no longer hide the bug (L2).
See [RCA 0010](rca/0010-secretary-db-locked.md).

## A child cannot re-enable pinch zoom (#201)
**Lesson:** the browser combines `touch-action` of the touched element and its ancestors, so if the page sets `pan-y` (no pinch), a child set to `pinch-zoom` still cannot zoom ([Chrome developers](https://developer.chrome.com/blog/touch-action)). For a zoomable picture, set `touch-action:none` on it and do pinch and pan yourself with pointer events and a CSS transform. Zoom about the point between the fingers: remember which picture point was under them at the start and solve the translate so it stays there.

**Lesson:** fake `PointerEvent`s (tests) have no active pointer, so `setPointerCapture` throws on them. Wrap it in `try`; on a real phone it still works.

## Moving a button: fix every test that uses it (#192)
**Lesson:** after hiding `#gear` (#192), the screenshot CI broke. I fixed only the line in the error, so the next CI run failed at the next `#gear` click (two red runs). When a UI element moves, `grep` its selector across all tests and fix every use at once. Check: `grep -c '#gear' take-screenshots.py` is 0.

## Sudo audit: a step's own children are not rogue runs
**Lesson:** `sudo bash -lc CMD` makes sudo log more than CMD: the login shell runs profile scripts and CMD starts helpers (`id`, `gh`), and each shows up as its own sudo-audited run. `audit-as-claude2` flagged them as "no step". Fix: a run inside a matched step's start..end window (plus 2 s) counts as a child, and the child count is printed. Gotcha: a rogue sudo inside that window would also hide as a child, so watch the count for spikes. Mutants: window 0 s and "no child check" both fail AA8. Check: `bash tests/test_audit_as_claude2.sh` prints ALL PASS.

## A missing `.git` is not data loss
**Lesson:** this repo is a plain folder that `tools/ship` pushes through the GitHub API ("no git needed", first line of `tools/ship`). Before raising an alarm about missing version control, check how the project's own tools reach it.

## A CLI that posts free text must refuse unknown flags
**Lesson:** `secretary done ID --react +1 "reply"` posted the words `--react +1` to GitHub six times, because `done` joined every word after ID into the reply. Any command that turns leftover words into published text should refuse flag-like words (`-x`, `--word`) it does not know. Keep text that merely starts with a dash (`"- step one"`) allowed by matching only a single flag-shaped word. Gotcha: a fix promised in a reply does not exist until it ships, so the mistake happened again one minute after the promise. See [RCA 0011](rca/0011-done-react-posted-as-text.md).

## Test data must be bigger than the limit it checks
**Lesson:** the browser check for the falling-rows animation (#133) still said "at most 5 rows" after the cap was removed (v5), and kept passing only because the fake board had 5 or fewer cards. A check about "rows beyond X" or "at most X" proves nothing unless the test data or the screen size actually reaches X. Shrink the screen or add data so the edge case happens, and assert that it happened (here: at least one falling card started below the screen).

## Measure position before an animation starts
The #133 v6 browser check read each card's position after the refresh, while the fall animation had every card shifted up by a transform, so no card ever looked "below the screen". It also counted only one of three card groups, so the fake data held 2 cards, not the 3 it needed. Fix: record positions before the click, and count every group the code under test covers. getBoundingClientRect includes CSS transforms.

## A bug you cannot reproduce: ship the fix with a report
No iPhone here for #203 (image paste did nothing). Besides the likely fix, the page now says what the paste held ("no picture in that paste (types: ...)"). Never silent: the next retest names the cause.

## Re-check a card is still open before handing it out
I chose #185 as claude2's pilot card at 22:25 CST, but the #188 ship at 21:52 had already fixed it (ship_running() in the Stop hook, tests 5s5 and 5s6). Cards go stale when a nearby fix covers them. Before assigning a card (to myself or another agent): grep the code for the behavior and run its tests, then pick. Check: the tests for the card's behavior fail (or don't exist) before work starts.

## A dimmed element behind a backdrop does not get the tap (#208)
**Lesson:** the comms-app sheets leave the "Claude todo" title showing, dimmed, in the strip above the sheet. It looks tappable, but the tap lands on the full-screen backdrop (`#modal`, `position:fixed;inset:0`), not on the title. So a link on the title alone does nothing while a sheet is open. Fix: on a backdrop click (`e.target===this`), compare the tap point with the title's `getBoundingClientRect()`. Gotcha: a locked page (`body.lock`, `top:-Y`) moves the title off screen when the list was scrolled; the rect then misses on its own, which is right (nothing visible to tap). Check: in the browser, `document.elementFromPoint(x,y)` at the title spot returns the backdrop while a sheet is open.

## /proc is shared between users: filter by uid (#185)
**Lesson:** Without `hidepid`, every user sees every process in /proc (checked: the `claude` and `claude2` accounts see each other's processes). A hook that asks "is a tools/ship running?" by scanning /proc also sees other accounts' ships, so one account's ship let another account's Claude go idle with cards still Queued. Check the `Uid:` line of /proc/PID/status against `os.getuid()`. Also give any "wait while X runs" rule a time limit (here 30 min, from /proc/PID/stat field 22 and /proc/uptime): `tools/ship` waits for CI with no overall cap, so a stuck run would hold the queue forever. Source: proc(5), https://man7.org/linux/man-pages/man5/proc.5.html (`/proc/pid/stat` starttime, `/proc/pid/status` Uid, hidepid mount option).

## Hook tests run from `claude -p` need a detached parent (#185)
**Lesson:** keep-working-on-stop.py skips everything when a parent process is `claude -p` (#84). Inside a headless pilot run, `test_work_hooks.sh` then fails 20 checks on unchanged main. Run it double-forked so it is reparented away from claude: `( ( bash tests/test_work_hooks.sh > out.txt 2>&1 ) & )`, then read out.txt. Compare against a baseline run on main before you trust any FAIL.

## A test that stops at the first failure costs one CI run per bug (#133)
**Lesson:** take-screenshots.py ran only in CI and stopped at the first failed check, so three ships (about 20 min each) each showed one more failure. When a test can only run somewhere slow, make it collect every failure and report them all at the end (`fail(msg)` appends; exit 1 if any). Gotcha: a check that measures layout while data is still loading is a race; force the worst case and measure in the same step. Check: break two checks on purpose; one run must list both. RCA: [0012](rca/0012-screenshot-check-one-failure-per-ship.md).

## Check real usage logs before estimating cost (#52)
**Lesson:** my first estimate for running Claude-sized work on another model assumed 20M tokens a day. [usage.md](usage.md) showed 200-300M cache reads a day, so the estimate was 10x low. Before any cost estimate, read the measured numbers first (wiki/usage.md, ccusage), and say which number the estimate is built on.

## Test UI changes in the user's default view (#208)
**Lesson:** the #208 title tap was built and tested in the sheet view. The app's default is conversation view (`conv` on unless set to "0"), where the issue fills the screen and covers the title. CI's screenshot check caught it. When a change depends on layout, find the default settings first (grep the localStorage defaults) and test in that view.

## Dry-run module tests in a full repo copy (#207)
**Lesson:** to test a patch without touching the repo (for example while a ship runs), copy the WHOLE repo, not only the module: a module-only copy failed about 320 comms-app tests even unchanged, because the tests read files elsewhere in the repo. Check: run the unpatched copy first; it must pass before any FAIL in the patched copy means something.

## Never cut user text silently (#207)
**Lesson:** the app cut replies at 9000-20000 chars and read only the first 20000 bytes of a request, so long replies arrived cut or failed as "bad json". Refuse what is too long with a clear message (413, "too long", text kept on the phone), and send large bodies on stdin (`gh api --input -`), because one argument may hold at most 128 KiB (MAX_ARG_STRLEN). Check: test at the limit, one past it, and with 4-byte characters. RCA: [0013](rca/0013-long-reply-cut.md).

## One source of truth, one shared rule (#219)
**Lesson:** the Now column had four writers, each correct about its own card and blind to the others, so it drifted again after RCA 0007 tied only one writer to the board. Tying writers together makes them agree more often; it does not remove the drift. Pick ONE source (the task lines), compute the derived view with ONE function, and make every writer and reader call it (board sync-now, the app's list, the wake timer). Refuse the old manual write path so nobody adds a fifth writer. Check: a test that puts the board and the source in disagreement and expects the source to win, in every reader. RCA: [0014](rca/0014-now-column-four-writers.md).


## A waiter must not match itself (#222)
**Lesson:** `until ! pgrep -f "bash tests/test_ship.sh"; do sleep 3; done` never ended: `pgrep -f` searches full command lines, and the waiter's own shell line contains that text. Wait on a PID (`while kill -0 $PID`) or a done-file instead, or make the pattern not match itself (`pgrep -f "[b]ash tests/..."`). Check: `pgrep -af PATTERN` before relying on it, and look for your own shell in the list.

## Don't edit the repo while tools/ship runs (#205, #206)
**Lesson:** `tools/ship` refuses to push when any file changed after its plan ("files changed while shipping: NOT pushed"). I lost two ships (about 10 min each) by editing the wiki and `tools/ship-tests.conf` while one ran. While a ship runs, draft new work in the scratchpad (or work on GitHub-only steps such as labels), then copy it in after the ship ends. Check: the ship output ends in "pushed", not "NOT pushed".

## A program as PID 1 in a container may ignore SIGTERM (#187)
**Lesson:** `podman stop` on the browser took 5.3 s and ended in SIGKILL: Chromium ran as PID 1, and the kernel does not apply default signal actions to PID 1, so an unhandled SIGTERM does nothing. `podman run --init` puts a tiny init in front (PID 1 = podman-init), which forwards the signal: stop took 0.3 s. Check: `podman exec NAME cat /proc/1/comm`, and time the stop.

## Check what a server really listens on before publishing a port (#187)
**Lesson:** Chromium 159 bound DevTools to 127.0.0.1 inside the container and ignored `--remote-debugging-address`, so `-p 9222:9222` reached nothing. Instead of fighting it, run the control script inside the container with `podman exec`: no host port at all, which is safer too. Check with `curl` from inside (`podman exec`) and outside.

## Dropping all capabilities can switch off an app's own sandbox (#187)
**Lesson:** With `--cap-drop=all`, Chromium's sandbox failed (`sys_chroot` check). Add back only the one capability it names (`--cap-add=SYS_CHROOT`), not `--no-sandbox`. Check that the sandbox is really on: the renderer's `/proc/PID/ns/user` and `ns/pid` must differ from the browser process's.

## Grep before adding a top-level name (#193)
**Lesson:** Before adding a function to a big file, `grep -n '^def NAME'` first. The app already had `when(iso)`; a second `when` would silently replace it and break other pages. Also smoke-run on real data, not only fakes: the real JSON had times as integers (microseconds), which the fake test data hid.

## Clear __pycache__ after a mutation test (#206)
**Lesson:** I broke a line on purpose (`return 2` -> `return 0`, same size), saw the test fail, then restored the file within the same second. The test still failed: Python checks a .pyc by source mtime (whole seconds) and size, so it reused the broken bytecode. After a mutation test, `rm -rf __pycache__` before the "restored" run.

## Equal z-index: the later element wins (#211)
**Lesson:** The Settings sheet and the issue view both had `z-index:10`, so the issue view (later in the page) covered Settings, and the button seemed dead. Give an overlay that can open on top of another overlay its own higher z-index. In the test, take the LAST CSS match for a selector (`re.findall(...)[-1]`): the later rule wins, and `#setmodal{` also matches inside a shared rule like `#modal,#newmodal,#setmodal{`.

## Raising one layer can bury another (#211)
**Lesson:** My first #211 fix put Settings at `z-index:12`. That fixed Settings but covered the `?` button (11), which must stay tappable over every sheet (#142). The unit tests passed; only the screenshot CI caught it. Before raising a z-index, list every layer (`grep -o 'z-index:[0-9]*'`) and test both sides: above what it must cover, below what must stay on top. A tie with an element earlier in the page is enough.

## A module copied for testing still needs its siblings (#210)
**Lesson:** I tested comms-app in a scratch copy and got 339 failures. The cause was not my change: the server imports code from two other modules that were not copied. Starting the server once by hand showed the real error in one line. Copy the whole `modules/` tree, or start the program once before reading a mass failure.

## An approval the agent can write is not an approval (#187)
A "yes" only protects against a tricked agent if the agent cannot write it. Here Claude and the user share one GitHub account (0010) and the todo app runs as Claude's Linux user, so any yes on GitHub or in the app is forgeable. The yes check still stops honest mistakes.
- Check: who else can write the approval? If the agent can, it guards mistakes only.

## Do not source every env file at once
`. ~/.config/claude-setup/*.env` let later files override earlier ones; a check then compared the wrong values and said the opposite of the truth. Read one value from one named file: `sed -n 's/^KEY=//p' FILE`.

## A test that pins exact HTML breaks on any insert (#209)
**Lesson:** Two old tests (SR2, CS2) matched the whole run of tags from the search bar to the list. Adding one switch between them failed both, though nothing they cared about changed. When a test checks order, match the parts it is about, or expect to update it with every layout change. Read the failing test before "fixing" the code.

## Browser tests share state between steps (#209)
**Lesson:** The #209 check failed in CI (Playwright is not installed locally): earlier steps had opened the red-dot issues, so the app (rightly) stored them as seen and no dot was left to filter. A step in a long browser script inherits localStorage from every step before it. Reset the state the check depends on (here: remove the seen keys, reload) at the start of the check.

## `x||default` swallows 0 in JavaScript (#226)
**Lesson:** The list had two "Queued" groups. `ORD[s]||2` was meant to default unknown statuses to Queued, but `ORD["Now"]` is 0, and 0 is falsy, so Now also became 2: an answered card jumped above the Now group. Look the key up instead (`s in ORD ? ORD[s] : 9`, or `??`). A second cause: the server sorted unknown statuses as Queued but showed their own name, and the page starts a new header at every name change. Rule: sort and label by the same key. Check: a test with an odd status must give exactly one header per status.

## A notifier only helps if every run is registered (#68, #180)
The secretary can tell me when a deploy run is approved or finishes, but only for runs added with `tools/secretary watch-run REPO RUNID #N`. I dispatched run 48870258480 without it, so its approval and failure went unnoticed for 17 hours. **Lesson:** right after `gh workflow run`, register the run with `watch-run`. Check: `tools/secretary` lists it as watching.

## CI cannot resolve SSH aliases (#68)
A host alias like `vps2` works here through `~/.ssh/config`, but the runner has none: "Could not resolve hostname". The private inventory now carries `ansible_host` itself, so syncing the file to the secret cannot drop it. **Lesson:** the file you sync to a secret must be complete on its own; check it with `ansible-inventory -i FILE --host NAME`.

## A second theme variable can default to the first (#216)
**Lesson:** #137 changed the chat bubble color by adding a dark-only rule with a copied hex, so the popup (same speaker) kept the old gray. To let some views follow a new color while others keep the old one, add a new custom property that defaults to the old: `body{--chat:var(--claude)}` and `body.dark{--chat:#2e3540}`. Light mode stays the same with no second hex, and the views that should not change (conversation view) keep `var(--claude)`. Check: the hex appears once in the CSS (`grep -o '#2e3540' | wc -l` is 1).

## Snapshot the context when the form opens, not when it sends (#212)
**Lesson:** The feedback form is a popup over the page it is about. Reading the page when Send is tapped would capture the popup itself (and whatever changed in between). `open()` takes the snapshot (`pgsnap()`: path + visible text) the moment the form opens and keeps it in `PG`; Send only formats it. Check: the + form (same popup, other mode) must attach nothing; the FB1 test failed when the snapshot was taken in every mode.

## The `hidden` attribute loses to any CSS `display` rule (#212)
**Lesson:** `hidden` is only a browser default style (`display:none`), so an author rule like `#newbox label{display:block}` beats it and the element shows. When an element both gets a display rule and is toggled with `hidden`, add a matching `...[hidden]{display:none}` rule. Source: [MDN hidden attribute](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Global_attributes/hidden). The unit test passed; only the CI browser test saw it, which is why that test exists.

## Markdown table parser: the |---| row is a "name" (#205)
A regex for a repo name in the first table column (`[A-Za-z0-9._-]+`) also matches the separator row `|---|---|`, so "---" became a repo. A test with a real table (header, separator, row) caught it. **Lesson:** test a markdown-table parser on a whole table, not just data rows; names start with a letter or digit. (The same regex in repo-fingerprints only adds a harmless extra exclusion.)

## A finding nobody sees is no finding (#205)
I first put check-file-modes as a second ExecStart in the daily unit. Its findings would only reach the journal: nothing on this server alerts on failed units (grep found no `--failed` check). **Lesson:** route every check's findings to the one place that is watched (here the P1 card), not to a log.

## Pinned reusable workflows ship in two steps (#205)
A caller pins `.../scan-for-leaks.yml@SHA`, so the SHA must already contain the workflow. Ship 1 adds it (old job kept), ship 2 switches the caller to ship 1's SHA. **Lesson:** a pin can only point at something already published.

## Test each bit class on its own (#205)
The check-file-modes tests used 644 and 755: both have group bits, so a mutation that ignored "other" bits (0o077 -> 0o070) still passed. A 604 case caught it. **Lesson:** when code tests a bit mask, give each part of the mask its own test case, or a narrower mask hides behind a wider one.

## A deny-list meets code that must name you (#205)
A GitHub `uses:` line must spell the owner literally (no expressions there), so the first caller of the reusable leak scan failed on its own owner name. Fix: the scanner skips only the owner token right after `uses:`; the rest of the line is still checked (two tests, two planted bugs caught). **Lesson:** when a rule hits something mandatory, make the narrowest exemption and test both sides of it.

## `gh run list -c` needs the full commit SHA (#205)
With a short SHA it returns nothing, and no error. A watcher built on it saw "no run" while the run had already failed. **Lesson:** use `git rev-parse HEAD` for the full SHA, and loop until a run ID appears before `gh run watch`.

## Scratch clones have no git login (#205)
Push with a per-command helper instead of changing global git config: `git -c credential.helper= -c "credential.helper=!gh auth git-credential" push`. Once the same command failed with "could not read Username" and worked on an identical retry (cause unknown). **Lesson:** after any push, prove it landed: `gh api repos/R/commits/main --jq .sha` equals the local HEAD.

## Private repos: Actions needs billing (#205)
Runs on private repos use paid minutes. With billing not set up, the run fails in 2 s with no steps; the annotation says "job was not started ... spending limit". Public repos are unaffected. **Lesson:** a run that fails with no steps is a platform refusal; read `gh run view ID` before debugging the workflow.

## `secretary done` with text posts it (#205)
`secretary done ID "note"` posted my private note on a PR. **Lesson:** to close an item that needs no answer (for example my own "Ported" comment), give no text; check `secretary status` shows outbox 0.


## Tests pinned to a selector list break when the list grows (#215)
**Lesson:** Adding the chat button to the shared title-icon rule (`#new,#refresh,#gear{` became `#new,#refresh,#gear,#chattab{`) failed four old tests (F1, GS1, HB1, D1) and one helper (HQ8) that matched the full selector text, though the rule's values did not change. Same root as the #209 lesson: a test should match the part it is about. For a CSS value, look the rule up by one selector inside the list (regex `[^{]*#refresh[,{]`), or in the browser read the computed style of the element. Check: add a harmless selector to the rule; no test about the values should fail.

## Prove "runs at app open" from source, not forums (#48)
For a closed app, read its source defaults. iSH's `UserPreferences.m` sets the launch command to `/bin/login -f root`; BusyBox `ash.c` reads `$HOME/.profile` for login shells; an Alpine container (`sh -l`) confirmed it. **Lesson:** three sources, each checkable, beat one forum answer.

## A startup hook must never block or nag (#48)
The daily send runs from the shell profile, so it must be cheap and quiet. **Lesson:** run once a day (date stamp), cap the time (`timeout`), log to a file, print one line only on failure, and retry next time instead of stamping a failure as done.

## Verify "shipped in SHA" on GitHub before posting it (#205)
The handoff and a status post said the old scan job was removed in 8a32a79; that commit only added the new job, and the removal ship had been stopped as a "duplicate". **Lesson:** before writing a SHA into a post or handoff, check `gh api repos/R/commits/SHA` shows the change (message and files). Check: `tools/ship --plan` listing a file you believe shipped means it did not.

## Run shellcheck in the wip folder before staging (#183)
Twice in one day, scripts staged from a wip folder failed the ship's shellcheck gate (#48 test, #183 scripts). The fix each time was small (quotes, a documented disable line), but it cost a full ship attempt. **Lesson:** run the CI shellcheck lines on wip files before copying them into the repo; staging is not the place to find lint.

## Read a number from its source right before posting it (#233)
A reply on #233 said 4 L1 runs; the log showed 14, and a correction had to follow. The figure came from memory of an earlier, partial count. Same family as the SHA lesson (#205): anything checkable in a post (count, SHA, time) is copied from command output in the same turn, not recalled. **Lesson:** run the count, paste its output next to the draft, then write the number. Check: every number in the draft has a matching line of command output above it.

## A rule that keeps failing needs a script, not a lesson (#107)
A plan left in sudo-plans/ after a good gsu run was stacked into the next "yes" and ran again, three times, even after a lesson said "remove plans that ran". Now retire-ran-sudo-plans.sh moves a plan once a run newer than it shows every step with exit 0. It runs in the unit that fires after every gsu window. **Lesson:** when a remembered rule fails twice, make the computer do it. Watch the edge case: an old OK run must not retire a NEW plan that repeats the same command (the `find -newer` check, test R8). Check: `ls ~/.local/state/claude-setup/sudo-plans/` is empty after a fully OK run.

## Test parsers on the real file shape (#231)
The gsu watcher read the plan title from line 1 of plan.md. Real stacked plans start with a blank line and "=== stacked plan ===", so the item said "Issue: unknown". The test's fake plan.md had the title on line 1, so it passed. **Lesson:** build test fixtures from a real file (`head` one), not from memory. Check: W13 uses the stacked shape and fails if the parser goes back to line 1.


## A headless startup tab cannot screencast (#187)
`Page.startScreencast` on the tab Chromium opened at startup failed with "Not attached to an active page", even after `Page.enable`; a tab made with `PUT /json/new` worked at once. **Lesson:** for page-level DevTools features, test on a fresh tab first; the `live` action falls back to a fresh tab at the same URL on that exact error. Check: the unit test "startup tab not attached -> fresh tab".

## podman :U keeps the folder mode (#187)
A bind mount with `:Z,U` gave the folder to the container user's sub-uid but kept mktemp's mode 700, so the host user could no longer read the frames. **Lesson:** create the folder with `mode 755` only when it is missing (`[ -d "$L" ] || mkdir -m 755 "$L"`): after the first mount the folder belongs to the sub-uid, so a later host `chmod` fails; the host can then read but not write it. Delete it with `podman unshare rm -rf`. Check: write in a throwaway container, `cat` on the host.

## A failed pipeline skips the cd, not the next command (#187)
`cp ... | rsync ... && cd $S && test; python3 patch.py` meant to patch a scratch copy. rsync was missing, so the `cd` was skipped and the patch ran in the real repo, during a ship (the push was already done, so no harm). **Lesson:** scratch work goes in a subshell that stops if the cd fails: `(cd "$S" || exit 1; ...)`, and copy with `cp -a`, not tools that may be missing. Check: `stat` the repo files after any dry run.

**Lesson (#48, 2026-12-12):** A shell alias is not an ssh host name. `alias rn='ssh user@server'` makes `rn` work alone, but `scp rn:file .` fails: scp and scripts only know names from `~/.ssh/config`. Ask which kind it is, or extract the target with `alias rn | sed ...` and use that.

**Lesson (#229, 2026-12-12):** Make a key check fail closed and prove it does. The video-frames build compares the RPM Fusion key fingerprint before `rpm --import`. The first build stopped with "gpg: command not found": the `&&` chain stopped, and nothing was imported. That is the right failure. A check that "passes" when its tool is missing would be worse than no check. Also: run untrusted-file parsers (ffmpeg on a stranger's video) in a no-network, read-only container rather than adding a third-party repo to the host.

**Lesson (#229, 2026-12-12):** Check that a test can fail for the reason it names. "A playlist with a URL is refused" passed with and without `-protocol_whitelist`, because ffmpeg 7 does not auto-detect a playlist named `/in/video`. The test only proved "non-video refused", so it was renamed. Likewise, "rebuild to get fixes" did nothing until the build used `--no-cache`: the cached build took 2 s, and dnf never ran.

**Lesson (#68, RCA 0015): "deploy passed" is not "it works".** Ansible's ok/failed counts say the steps ran, not that the feature works. VPS2's deploy passed while its log receiver had just been wiped: the rhel-system-roles logging role, with `logging_purge_confs: true`, replaces everything the previous call wrote, so two calls on one host means only the last one survives. Check: after a deploy, test the result end to end (`logger` a line, find it on the receiver). Pattern: when a role "owns the whole config", build the config once per host and call it once.

**Lesson:** the activity log linked issues as `./#N`, but the app opens an issue only from `?open=N` (#146), so the link opened just the list (#177). Before inventing a link format, grep for the one the app already reads. Test the click in a browser, not only the HTML text: the old HTML test passed while the feature was broken. Check: screenshot 20b shows the issue sheet after the click.

**Lesson:** the #236 screenshot fixture had only `yes|no`, and "no" buttons are hidden, so the picture showed one colored button and the mid color was never seen. A visual check needs fixture data that exercises every variant; make the test fail when a variant is missing. Check: the fixture asks `yes|later|no`; the screenshot step fails without a mid button.

**Lesson:** a usage hint like `done ID "reply"` is easy to copy as a real command, and then the placeholder gets posted publicly (#48, #235). When a tool prints example commands, make the tool refuse the example's placeholder values. Check: `secretary done N "reply"` exits 2. RCA: [0016](rca/0016-placeholder-reply-posted.md).

**Lesson:** a rule that lives in one tool (the app: "a newer comment ends the question") is easy to break from another tool (the secretary posted a closing note after my ask, so the buttons vanished on #177). Put the guard where the write happens, not only where it is read. Check: `secretary say "#N" "note"` after an open ask exits 2. RCA: [0017](rca/0017-closing-note-hid-ask.md).

**Lesson (#228, 2026-12-12):** UI state that must survive a re-render lives outside the DOM and is applied by the pass that already runs after every render. The comms-app list is rebuilt from scratch on each refresh, so a "folded" class on a header would vanish within seconds. The fold set is kept in `localStorage` and `filter()` (already called at the end of every `show()`) hides the folded cards: one code path covers tap, refresh, and reload. Check: fold, reload, the group is still folded (browser step in take-screenshots.py). Gotcha: code tests `li.className=="grp"`, so the folded flag is a `data-f` attribute, not an extra class that would break that comparison.

**Lesson (#214, 2026-12-12):** before changing CSS, grep every rule for the selector, including compound ones (`body.list.sup #sbar`). The search bar looked "not sticky" only because a later plain `#sbar{position:relative}` won whenever the scroll-up class was off. When a user's new wish contradicts an older one (#175 hid search on scroll down), keep the old behaviour as a setting instead of deleting it.

**Lesson (#241, 2026-12-12):** when two pages share a body class (activity and live both use `dark stats`), the class cannot tell them apart; hide "this page's own menu item" by `location.pathname` instead. Also: a first test run with odd failures while another heavy process starts (claude2 on a low-memory server) is a flake until a rerun shows otherwise; rerun before debugging.

**Lesson (#234, 2026-12-12):** run a mutation test on every new check, not only on the feature. My "file not rewritten" test compared inode numbers; with the guard removed it still passed, because the filesystem reused the freed inode for the next temp file. Backdate the mtime (`touch -d 2001-01-01`) and check it stays old. Check: remove the guard and see RE2 fail. Also: a hardcoded test port gave 149 false failures when another worker held it (`ss -ltnp` showed the port in use); the test now takes TEST_PORT.

**Lesson (#244, 2026-12-12):** a sort key is a tuple, so its order is the rule. The app had `(group, not new, priority)`, so a new P3 jumped over an older P1, while the board CLI sorted by priority and looked right; the two views disagreed. Fix: `(group, priority, not new)`. Gotcha: other code indexed the tuple by position (`r["k"][2]` for the red-dot sort), so reordering it means updating every index. Check: NW1 expects a new P4 after an old P3; swapping the key back makes it fail.

## Read the CI server log before guessing a cause (#234)

**Lesson:** the recents screenshot check failed in CI and I guessed "race" and shipped a wait loop. It failed again. The server log in the failed job showed `GET /api/issue/4 502` every time: the fake GitHub has no issue 4, so the view was never recorded. One `gh run view --log-failed | grep api/` would have shown it before the first fix. Check: rerun the server with the same fake and curl the exact request (issue 4 -> 502, issue 8 -> 200 and on top of recents).

## A new file is a tree edit too (#233)

**Lesson:** I wrote a new plan file while a ship was running. The ship checks the plan gate at the start, but the push copies the tree at push time, so a file written in between can go out untested. This time the ship had already chosen its 2 files, so nothing leaked. Rule: no repo writes of any kind, including new files, until the ship's output says it pushed. Check: the ship log's "changed:" list matches what you meant to ship.

## Whole-page string checks break on every insert (#233)

**Lesson:** Adding the Updates bell and view failed 6 old checks (SR2, CS2, RE6-8). They pinned long exact runs of markup, so any new element in between broke them, even though nothing they cared about changed. When a check fails after an insert, first ask "did the behaviour break, or only the pinned string?", then pin the new markup on purpose. Also: the app's CSS is served at /app.css, not inside the page, so a CSS check against the page HTML can never pass. Check: `curl -s $U/app.css | grep -c RULE`.

## Lesson: a patch script must check every anchor before writing (#247)
My patch script wrote each replacement as it went. The second anchor matched twice, so it stopped with the file half patched. My first fix then anchored on the wrong function (two functions end with the same lines).
- Fix: check that every anchor matches exactly once, then write once. Keep a copy of the original, and restore it before trying again.
- Check: run the tests; 17 failures pointed at the wrong function.

## Lesson: make a test fixture as real as the thing it stands for (#107)
My first test repo for the exam runner kept the hidden test in the base commit. Real exam items do not (the fix adds the test), so the runner never had to create the test's folder, and that bug stayed hidden. A mutant that skipped placing the hidden test also passed. Once the fixture matched reality, 4 checks failed on the real runner.
- Fix: build the fixture the way real data looks, then run mutants to see that each check can fail.
- Check: `bash tests/test_run_worker_exam.sh` (10 ok); each mutant gives at least 1 FAIL.

## Lesson: hidden tests that pin names need the names in the brief (#107)
The #247 tests check an exact JSON key ("removed") and an audit name ("unreact"), and the fake GitHub answers only one way of solving it. A worker with a correct but different fix would fail. So that exam brief states the interface; it tests following a spec, while the other items test finding the cause.
- Check: before adding an exam item, read its tests and ask "would another correct fix pass?" If not, name the pinned parts in the brief.

## Lesson: an exam item is fair only if another correct fix can pass (#107)
- What: before using an exam item, ask "could a different but correct fix pass these hidden tests?" If the tests grep exact source strings or pin constants the brief does not state, the answer is no.
- Why: the first real run (207) failed 3 tests even though the worker's fix was correct: it chose GitHub's 65536 limit, the tests wanted 60000 and an exact app.js string. The score measured mind-reading, not skill.
- How: state every pinned value (limits, status codes, exact messages, defaults) in the brief, or retire the item. Items whose tests grep the code layout (186, 212) were retired; 207 and 231 got an "Interface" section.
- Check: rerun the worker on the fixed brief and compare.

## Lesson: a restart limit only works if restarts fit in its window (#245)
- What: `Restart=on-failure` with `RestartSec=30` and the default start limit (5 starts per 10 s, systemd.unit(5) `StartLimitIntervalSec=`) never trips: the starts are 30 s apart, so no 10 s window ever holds 5. A crashing app restarts forever.
- How: set the limit in [Unit] so that burst x RestartSec fits in the interval: `RestartSec=10`, `StartLimitBurst=3`, `StartLimitIntervalSec=300`. After 3 crashes in 5 min the unit stays failed, and the health runner (#224) takes over.
- Check: `systemctl --user show UNIT -p RestartUSec -p StartLimitBurst -p StartLimitIntervalUSec`. tests/test_service_restart_guard.sh fails on any long-running unit without these keys.

## Lesson: shipped is not live until the service reloads (#236)
- What: comms-app runs Python from the working tree. A green ship changed nothing the user could see until a manual `systemctl --user restart`. I forgot that step once.
- How: tools/ship now restarts, after green CI only, every active user service whose ExecStart runs a file in a `modules/<dir>/` with a changed file. Match the whole argv (ExecStart's `path=` is just python3), and keep the trailing slash so `modules/web/` does not match `modules/webx/`. It never restarts the unit it runs in (its ControlGroup holds this process, /proc/self/cgroup), because that would kill the ship.
- Check: the ship output prints `UNIT: restarted, active`. Tests R1-R3 in tests/test_ship.sh, plus 4 mutants.

## Lesson: mark every automated comment, or it comes back as work (#167)
- What: board's 48 h auto-close posted the user's wording ("closed due to no response after 48 hours") without the `[claude]` mark. The secretary took 8 of these for user comments and woke me for nothing.
- How: anything my tools post under the user's account starts with `[claude]`, the one mark the secretary skips (tools/secretary MARK).
- Check: grep new `gh issue comment` / `-c` / `--body` calls for the mark. Test QC1 in tests/test_board.sh.

## Lesson: "is_global" is not "safe to fetch" (#117)
- What: Python's `ipaddress` says `is_global` is True for NAT64 (`64:ff9b::/96`) and for global multicast (`224.0.1.1`). NAT64, 6to4 and Teredo addresses embed an IPv4 address, which can be a private one.
- How: in an SSRF guard (a check that a fetched URL cannot reach this server or the private network), add an explicit block list (NAT64, 6to4 `2002::/16`, Teredo `2001::/32`), check `is_multicast`, unwrap `::ffff:` mapped addresses, and refuse this host's own public addresses too.
- Check: G1-G4 in modules/agent-firewall/tests/test_fetch_url_safely.sh.

## Lesson: a new test can quietly rewire an old one (#117)
- What: I put a new test between an older test's call and its check. The shared `out` variable now held the new test's result, so the old check tested nothing. Only a mutation run showed it (a mutant that had been caught survived).
- How: keep each test's call and check together; add new tests after the last check, not inside a group.
- Check: rerun the mutation script after adding tests; survivors must stay at 0.

## Lesson: a prefix match needs its delimiter (#239)
- What: matching PR branches for card 18 with `claude2/18` would also match `claude2/185-...`. The real board has a PR on branch claude2/185-*, so this is a live risk.
- How: include the delimiter in the prefix (`claude2/18-`), and test with a number that is a prefix of another.
- Check: the test has cards 18 and 185; a mutant without the `-` fails it.

## Lesson: check a tool exists before chaining on it
- What: `command -v jq && python3 ...` did nothing: jq is not installed, so the chain stopped silently and the edit never ran.
- How: do not chain unrelated steps with `&&` after a probe; use python3 (always present) for JSON.
- Check: `command -v jq` prints nothing on this server.

## Lesson: add fields without changing a shared return value
- What: the router needed labels from tools/board. Changing `rank_of()`'s return would break its callers and test BR2.
- How: add a new helper (`labels_of`) and a new field; leave the old function's output as it was.
- Check: the old test (BR2) passes unchanged; the new one (BR3) covers the field.

## Lesson: test cached reads through the real write path
- What: a test flipped a fixture file, then read /api/issue twice. The second read came from the issue cache, so the change never showed (#253).
- How: do what the user does: tap pin (a `gh -X` write that clears the cache), then read. That also tests the cache clearing.
- Check: mutant `"pin": False` fails PN9; the real code passes.

## Lesson: a oneshot unit kills what it starts
- What: claude-wake.service is `Type=oneshot` with the default `KillMode=control-group`. When its script ends, systemd kills every process still in its cgroup, including a `setsid` child (#239).
- How: start long-lived children in their own scope: `systemd-run --user --scope --collect --unit=NAME CMD`. It execs CMD, so the pid stays the same.
- Check: in a test oneshot, the setsid child was gone and the scoped one was alive; `/proc/PID/cgroup` ends in `NAME.scope`.

## Lesson: a pid alone does not name a process
- What: pids are reused. A stored pid can point at a new, unrelated process later (#239 router).
- How: store the pid plus its start time (`/proc/PID/stat` field 22) and compare both before any kill. Also check the uid and the cmdline.
- Check: route-stop tests T1-T10: a changed start time -> "gone", another user's pid (pid 1) -> refused.

## Lesson: migrate a schema only under the lock
- What: two router runs at once could both run `ALTER TABLE ADD COLUMN`; the second fails with "duplicate column".
- How: open and migrate the database only after taking the flock that serializes runs.
- Check: tools/route-cards-to-workers `db()` docstring; parallel-run test in tests/test_route_cards_to_workers.sh.

## Lesson: run the CI gate at plan time
- What: a shellcheck error was caught only at ship time, after the plan was approved, so the ship stopped late (#239 RCA).
- How: `tools/ship --plan` now runs the same shellcheck as CI and saves no plan when it fails. The ship-time check stays as a second defense.
- Check: tests/test_ship.sh SC0 (bad .sh -> no plan saved). Mutant: drop the check -> SC0 and SC1 fail.

## Lesson: guard a sed line number
- What: `n=$(grep -n ...)` came back empty, so `sed -i "${n}s|a|b|"` edited every matching line instead of one.
- How: use `: "${n:?no match}"` before the sed, or anchor the sed on unique text instead of a line number.
- Check: `grep -c` on the edited pattern equals 1.

**Lesson (#255, 2026-12-12):** a CSS ticker that loops without a jump: put the text in twice (the copy `aria-hidden`, a gap as `margin-left` on the copy only), and slide by exactly one copy plus the gap, measured in px (`--w`). Measure before adding the padding or gap, or the "does it fit?" test is wrong. Rebuild the rows only when the data changes; removing and re-adding the animation class restarts the scroll from the left, which looks like a glitch on every poll. Check: the browser test reads the row's `left` twice, 0.7 s apart, and the second must be smaller.

**Lesson (#255):** two writers of one name = two lines on screen. `route-act` writes claude2's card into my status folder, and claude2's hook writes its step into its own folder, so the page showed claude2 twice. Merge by name at the reader (newest step, newest task) instead of making the writers coordinate. Check: CS6 has both files and expects one block.

## "Built" reads as "live" (#255, 2026-12-12)
**Lesson:** I wrote "Built: ..." before the ship; the user opened the app, saw the old bug and reported it again. In status replies say where the change is: "tested here, not live yet (ship at HH:MM)" or "live now". Only "live" after the live check passes.

## Fake secrets in tests: build them at runtime (#258, 2026-12-13)
A literal fake token (`ghp_...`) in a test trips the pre-push secret scanner even with a "fake" label. Build it when the test runs (`TOK="ghp_$(printf "%036d" 7)"`): the scanner sees no literal, and the redaction test still gets a real-shaped token. Also check that the test reaches the code: a token placed past an 80-char cut never got redacted, so the test proved nothing until the token moved to the start of the line. Mutation (redaction off) now fails test 9.

## Check the mutant, not only the test (#262, 2026-12-13)
To prove a test catches a missing guard, I disabled the guard `[[ ... ]] || { refuse; }` with sed. My first two tries (`true &&`, `false ||`) made it refuse everything instead, so every test failed and proved nothing. The right mutant was `true ||`. Check: the failures must be in the test for that guard (here AW4), not across the board. If everything fails, suspect the mutant first.

## Aim mutants by line number, then read the diff (#262, 2026-12-13)
A sed mutant meant for `sweep()` matched the same text `self.stop(worker, card, pid, st)` at an earlier line (the card-closed path), so the "sweep" mutant tested the wrong code. The test still failed, which looked like proof. Fix: aim with a line number (`sed -i '287s/.../.../'`) and always print `diff` of the mutant before trusting the result.

## Do only the asked change in UI tweaks (#255, 2026-12-13)
The user asked for "larger" status text. I also added a ticker for long rows, and went from .8em to full size. Both came back: the ticker "way too distracting", the size "too big". Fix: static rows with "...", tap to expand, .9em. Lesson: for a UI tweak, change the one thing asked, in a small step (.8 -> .9, not -> 1.0), and offer extras as a question instead of shipping them.

## Lesson: rename a term without editing history
- What: accepted decision records must not be edited, but they still use an old name ("sudo window", #227). Readers would not know it is the same tool as "gsu run".
- How: put the pointer where every reader passes: one "Names:" note in the wiki index plus a short tag on each old-name link. The records stay as written.
- Check: test_gsu_wording.sh fails if an index link with the old name lacks the tag, or the note is gone (mutation-tested).

## Lesson: `pgrep -f` can match its own wait loop
A loop like `while pgrep -f "tools/ship X"; do sleep 20; done` never ends when it runs inside `bash -c '...'`: the shell's own command line contains the pattern, so pgrep always finds it. Wait on the process ID instead (`while kill -0 $PID`), or match the program exactly (`pgrep -x`). Check: the loop exits within one interval after the job ends.

## Lesson: match a process by its role in argv, not a substring (#250)
- What: Stop all waits for a running `tools/ship`. My first check matched "tools/ship" anywhere in the first 3 argv words, so `grep tools/ship` or `less tools/ship` made Stop all wait up to 10 minutes.
- How: a ship is argv[0] = `.../tools/ship`, or argv[0] = python and the first non-flag argument = `.../tools/ship`. Anything else (an editor, grep, a script that only takes it as an argument) is not.
- Check: test A8 (grep, less, `python3 x.py tools/ship` are not ships) and A8b (a direct run is); both mutation-tested.

## Lesson: export STATE_DIR in every test harness (#250)
- What: two test harnesses set `STATE_DIR` but did not export it, so the router and route-start under test read the REAL state folder. A real STOP-ALL file there would have changed the test results (or the reverse: a test could have written there).
- How: `export STATE_DIR=$T/state` next to the other fakes. When a tool reads an env var, the harness must export it, not just set it.
- Check: SA11/SA12 only pass when the switch file lives in the temp folder.

## Lesson: one bad card must not block a queue (#239)
The router tried only the top Queued card per worker. That card
(#196) had no "[claude] Plan:" comment, so route-start exited 2
on every run and claude2 sat idle for an hour. Fix: on a failed
start, try the next card in the same run. Also: post the Plan
comment in the same step that queues a card for a worker.
Check: tests A12/A13; mutation "single try" fails both.

## Lesson: rename everywhere, even when it is slow (#227)
I renamed "sudo window" to "gsu run" in prose only and kept the old
file, path and unit names, because changing root-owned paths is
work. The user overruled it: a half-renamed thing costs more later,
since every reader has to learn both names and guess which is
current. The slow but correct way: rename the words, the files, the
paths and the units, keep the old paths as dated symlinks, and plan
a step that removes them. Check: grep for the old name finds only
history files and the dated symlinks.

## Lesson: a mutation test needs an input that hits only that guard (#264)
- What: mutating the left word boundary of the deny regex survived. The test inputs ("pseudocode") were also stopped by the right boundary, so removing one guard changed nothing.
- Fix: one input per guard, built to pass only because of it: "xsudo tool" (left side only), "dnfx tool" (right side only).
- Check: apply the mutation; exactly the targeted test must FAIL (8 of 8 caught in step 1 of [l1-dispatch](plans/l1-dispatch.md)).

## Lesson: in a sequential test file, put a new case after the check, not between run and check (#264)
- What: I inserted the closed-card case (D26) right after D17's run line. D26's run overwrote `$rc` and `out`, so D17's check read D26's result and failed.
- Fix: each case is "set up, run, check" as one block; insert whole blocks only between blocks.
- Check: the full file passes, and a mutation of the new guard fails only the new case.

## Lesson: a wrapper's env names must not clash with the env of what it wraps (#264)
- What: the wake hook first used `DISPATCH_CMD` for "the sweep to run". The sweep itself reads `DISPATCH_CMD` as "the dispatch to call", so the wake setting would have leaked into the sweep and made it call itself.
- Fix: name the wake setting after its own job (`SWEEP_CMD`). Before adding an env name, grep the tools it calls for that name.
- Check: `grep -rn SWEEP_CMD tools/ modules/` hits only the wake script and its test.

## Lesson: test temp files need names that no fake already uses (#264)
- What: wake test 18 wrote the call order to `$T/order`. The fake board already writes `$T/order`, so both wrote to one file and the test failed for the wrong reason.
- Fix: grep the test file for a temp name before using it (`grep -n '\$T/order'`); pick a unique one (`$T/wo`).
- Check: the new case fails only under its own mutation.

## Lesson: step CSS animations by seeking, but block animationend (#196, 2026-12-13)
- What: to check a refresh animation frame by frame (10 fps) without a video recorder or ffmpeg, pause every animation (`document.getAnimations()`, `pause()`) and set `currentTime` to 0, 100, 200 ms, taking a screenshot at each step. It is exact and needs nothing new installed.
- Gotcha: seeking an animation back from its active phase into its delay fires `animationend` ([CSS Animations 2, 5.1 Event dispatch](https://drafts.csswg.org/css-animations-2/#event-dispatch): active -> before). The app removes its `drop` class on that event, so one row (the one exactly at the end of its delay when paused) seemed never to fall. That looked like the bug the card describes, but it came from the test.
- Fix: while seeking, add a capture listener on `window` that stops `animationend` before it reaches the app's listener on `document`.
- Check: the #196 check in take-screenshots.py passes with the fix. With the old 5-row cap put back, it fails: 13 of 17 rows in view did not fall.

## Lesson: secrets go on stdin, never argv (#187, 2026-12-13)
- What: the app passes typed text (passwords) to `input-browser.py` as JSON on stdin. Command-line arguments are visible to every local user in `ps` and `/proc/PID/cmdline` ([proc(5)](https://man7.org/linux/man-pages/man5/proc.5.html), "cmdline"); stdin is not.
- Pattern: log only what the user would not mind seeing (the length, the field type), never the value. Test it with a sentinel string: put a unique secret in, then grep the log, stdout, stderr and the HTTP reply for it.
- Check: `test_input_browser.sh` "log never holds the typed text" and comms-app BT5; a mutant that passes the text in argv fails BT1.

## Lesson: a tap must map to the frame the user saw (#187, 2026-12-13)
- What: the live view polls a new frame every second. If the page swaps the image before the new one has loaded, or the remote page changes between frame and tap, the click lands on something else (worst case: a Buy button).
- Pattern: send with every tap the URL and time of the frame on screen. The server refuses (409 "look again") when the frame is more than 3 s older than the newest or the URL changed. In the browser, swap the image only in the new image's `onload`.
- Check: comms-app BT4 (stale or missing frame time -> 409); input-browser "tap on an old page: 4".

## Lesson: `git apply` works outside a git repository (2026-12-13)
- What: my working tree is not a git repo (decision 0025: code lives on the public repo). Merging a worker PR still needs its change in my tree. `gh pr diff N | git apply --check` then `git apply` works in a plain folder (seen here: PR 11 applied, files present; [git-apply docs](https://git-scm.com/docs/git-apply)).
- Gotcha: `git status` afterwards fails ("not a git repository"); that is not a failed apply. Check the files instead.

## Lesson: an optional systemd step: `ExecStart=-` (2026-12-13)
- What: a `-` before the command path makes systemd ignore that command's failure ([systemd.service(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html), table "Special executable prefixes"). Used for a sweep step that must not stop the wake hook.
- Gotcha: the failure is then silent; the step must log or alert on its own.

## Lesson: modules that only exist in the container (2026-12-13)
- What: `websockets` (used by control-browser.py) is installed in the browser image, not on the host. Code the app runs on the host must call into the container (`podman exec -i claude-browser python3 -I /opt/input-browser.py`), not import the module.
- Check: tests use fakes for the page, so they pass on the host; the real path needs the container (open item: real click test).

## Lesson: name test sentinels neutrally (2026-12-13)
- What: a fake value in a test, `SECRET = "S3cr3t-..."`, tripped the gitleaks rule `generic-api-key` in public CI (the rule looks at the variable name plus the value). Renamed it `TYPED = "typed-sentinel-zqx"`.
- Gotcha: CI also scans git history, so the rename alone is not enough; the old commit's fingerprint goes in `.gitleaksignore` with a comment (modules/monitoring/leak-scan/README.md).
- Check: `gitleaks dir` on the file and `gitleaks git -i .gitleaksignore` on a fresh clone both say "no leaks found".

## Lesson: carry an animation across a redraw with a negative delay (#133, 2026-12-13)
- What: the refresh drop had to start at the tap, but the fresh list from the server redraws every row a moment later, which would restart the fall. Fix: note the tap time `t`; on each (re)draw set each row's `animation-delay` to its planned delay minus the time already gone. A negative delay starts the animation "immediately, but partway through its cycle" ([MDN animation-delay](https://developer.mozilla.org/en-US/docs/Web/CSS/animation-delay)), so the new row continues where the old one was. Skip rows whose fall is already over (delay <= -duration), or they jump.
- Also: do not redraw at all when the fresh data equals the saved copy (`JSON.stringify` compare, as `live()` already did). That is the usual case for a refresh.
- Gotcha: the tap-time drop skips lines that are still empty (the usage line fills from its own fetch). Run drop(t) again when the list lands, even if nothing changed, so late lines join; CI caught this ("reload: status lines did not drop").
- Gotcha: a whole test run going red at once (137 fails) was again a port held by another worker; run with `TEST_PORT=<free port>` (see #234 above) before suspecting the change.
- Check: removing the drop call before the fetch makes RF5 fail (only RF5).

## Lesson: a worker never reads PR comments (#239 step 3a, 2026-12-13)
- What: a claude2 run ends once its PR is open, so a review comment or a red CI run on that PR is seen by nobody. Fix runs: the router notices "conflict" or "ci failed" on the route's own PR and starts a new run with `route-start --fix URL`. The prompt carries a fixed phrase only, never check names or PR text (those are written by whoever can push, so they are untrusted).
- Gotcha: count fix rounds per PR URL, not per card; a new PR starts fresh. Cap (2) and gap (10 min) stop a loop on a test that can never pass.
- Check: tests G0-G20 in `tests/test_route_cards_to_workers.sh`.

## Lesson: rebasing a worker branch by hand (2026-12-13)
- `git -c user.name=... -c user.email=...` sets an identity for one command without touching config.
- `core.commentChar` matters if a commit message line starts with `#` (issue numbers): git may strip it. Use `--cleanup=verbatim` or a different comment char.
- Push with `--force-with-lease`, never plain `--force`: it refuses if the branch moved since you fetched.
- Gotcha: deleting conflict markers by hand can eat the blank line between two blocks. Diff against both sides afterwards.

## Lesson: statusCheckRollup has two shapes (2026-12-13)
- What: `gh pr view --json statusCheckRollup` mixes CheckRun items (`name`, `status`, `conclusion`) and StatusContext items (`context`, `state`). Code that reads only `conclusion` misses a red commit status. Red = conclusion in FAILURE/CANCELLED/TIMED_OUT, or state in FAILURE/ERROR. Source: [GitHub GraphQL StatusCheckRollupContext](https://docs.github.com/en/graphql/reference/unions#statuscheckrollupcontext).
- Check: tests P5-P14 cover both shapes.

## Lesson: anchor mutants on code, not comments (2026-12-13)
- What: a mutation test replaces a piece of code and expects some test to fail. If the target text also appears in a comment above it, a replace-first-match edits the comment, the code is unchanged, and the mutant "survives" for the wrong reason (or "is caught" by luck).
- How: pick target text that occurs once, in code (`== "CONFLICTING":`), and `assert` it occurs before editing. A survivor that is real (here: "only the route's own PR counts") means a missing test; add it (G20).

## Lesson: an isolated `claude -p` judge (#239 step 3b-0, 2026-12-13)
- What: to let a model judge untrusted text (a PR diff), give it nothing to act with: `--tools ""` (no tools), `--strict-mcp-config` (no MCP servers), `--setting-sources ""` (no settings or hooks), `--no-session-persistence`, and run it from an empty temp folder so no CLAUDE.md is loaded. Ask for `--output-format json --json-schema ...` and still validate the result in plain code before using it.
- Gotcha: `--bare` would skip even more, but it needs an API key; with an OAuth login it fails. Source: `claude --help` on this server.
- Gotcha: fence untrusted text with a random tag per call and strip that tag from the text first; a fixed fence word can be typed by the attacker.
- Check: tests R3-R9 in `tests/test_review_worker_pr.sh` read the fake claude's args, stdin and cwd.

## Lesson: test helpers one run off at a state change (2026-12-13)
- What: the router test helper `review` ends on the run that moves a route running -> review. That run `continue`s, so the review step only runs on the next run. Every new check was one run behind, and the first failures looked like a broken feature.
- Gotchas in the same hour: the helper called `reset`, which deleted the file the test had just written (write test inputs after the helper, not before); the log file kept growing across runs (clear it after setup); an "age the row" step in one test made the next test's "within 1 hour" case false.
- How: print the state right after the helper (`echo "DBG $(rv) / $OUT"`) before changing code.

## Lesson: grep a log by its verbs, not the whole line (2026-12-13)
- What: a check "only read calls to gh" grepped the whole gh log for write words; `--json title,body,comments` matched "comment". Cut the first two words (`cut -d" " -f1,2`) and compare them with an allow-list instead.

## Lesson: freeze an animation at an async moment you cannot hook (#196, 2026-12-13)
- What: to check the refresh drop when the fresh list lands mid-fall, the test had to pause every animation at the exact moment the redraw ran. Wrapping the app's `drop()` failed: `app.js` is one closure `(function(){...})()`, so `window.drop` does not exist. Fix: a `MutationObserver` on `#list` (childList). Its callback is a microtask queued by the redraw, so it runs right after the callback that did `show()` + `drop(t)` and before any frame paints ([HTML: microtask checkpoint](https://html.spec.whatwg.org/multipage/webappapis.html#perform-a-microtask-checkpoint)). Pause `document.getAnimations()` there.
- Gotcha: rows mid-fall have a transform, so `getBoundingClientRect()` puts them above the screen; "rows in view" counted 6 instead of 18. Measure with every animation set to its end, then step from the landing point.
- Gotcha: keep the `Animation` objects in a variable. Once an animation (with no forwards fill) is past its end, it drops out of `getAnimations()`, so lists fetched again no longer line up by index.
- Gotcha: rows that started falling at the tap may be in their last bounce when the data lands (5 px up). Check "drop still running" (`currentTime < endTime`), not "far above its place".
- Check: removing the re-drop after the data lands makes `#196b` fail and leaves the tap-time check `#196` green.

## Lesson: show the question next to its answer (#48, 2026-12-13)
- What: the user answered my button question on #48 with "a". The reply reached me alone, without the question, and I took it for a stray tap. Now `secretary next` prints "ANSWERS YOUR QUESTION" with my last ask-marker comment on that issue, when it was queued before the reply.
- Why: a one-word reply only makes sense next to its question. The outbox already holds every question I asked, so this needs no new state.
- Check: `tests/test_secretary_say.sh` Q1-Q3. Each of three mutants (no time check, no marker check, line never shown) fails 2 tests. On the real queue, item 934 ("a") now gets the a|b question.

## Lesson: pass big data on stdin, not as one argument (2026-12-13)
- What: the router stopped (`route-prs: /usr/bin/python3: Argument list too long`) once PR 14 landed. `gh pr list --json ...statusCheckRollup` for 14 PRs was 132084 bytes, passed to `python3 -c` as one argument. Linux caps one argument at 32 pages, 128 KiB (`MAX_ARG_STRLEN`, `man 2 execve`), separate from the larger total `ARG_MAX`.
- How: `printf '%s' "$J" | python3 -I -c '...json.load(sys.stdin)...'`. `printf` is a bash builtin, so no exec and no limit.
- Check: test P15 feeds >128 KiB of fake gh output; the old argv version fails it. Data that grows with time (PR lists, logs) will cross the limit one day: never pass it via argv.

## Lesson: optimistic UI must outlive a redraw from stale data (#248, 2026-12-13)
- What: tapping a suggestion hid the buttons at once (#101), but the reload 800 ms after a good post, and the 5 s poll, redrew the issue from GitHub data that did not hold the new comment yet, so the buttons came back until the comment appeared. A failed post never brought them back at all (the poll redraws only on changed data).
- How: keep the sends in flight per issue (`PEND[n]`: text, message count at send, time). Every redraw re-adds their bubbles and hides the buttons; an entry ends when a new user comment holds its text (only comments past the count at send, so an older equal answer does not count), after 60 s, or on failure (then redraw, so the buttons return).
- Check: the browser test answers the post with success while the issue data stays old; buttons must still be hidden after the reload. Dropping the "hide while pending" rule makes it fail.

## Lesson: an outer timeout must fit the inner one (2026-12-13)
- What: the wake script ran the router under `timeout 120`, but the router waits up to 900 s for a shadow review. A slow review would be killed before its row was saved, so every 2-min tick would start a new paid review.
- How: the router now saves the row (rc 2, retry in an hour) before it starts the review, and the wake script allows 960 s. Either fix alone stops the loop; both keep it correct.
- Check: test V12 (fake review does `kill -9 $PPID`): rc 2 row, no new review on the next tick. The mutant without the early row fails both V12 checks.
- Pattern: when nesting timeouts, write down every layer (wake 960 > router 900 > claude 600) and save "started" state before the slow step.

**Lesson:** a lint allow-list should fail on stale entries too, not only new ones. Then the list can only shrink: each token swap must delete its line, so nobody forgets the cleanup (#217, `check-app-css-tokens.py`).

## Lesson: undo a mutation with the inverse edit, not `git checkout -- FILE` (#255, 2026-12-13)
- What: my change to serve-comms-app.py was not committed yet. I mutated one line with `sed`, saw the test fail, then "restored" with `git checkout -- FILE`. That reset the file to HEAD and wiped my real change too, not just the mutant. The next test run looked fine only because I re-applied the edit.
- How: commit the change first, then mutate (now `git checkout -- FILE` restores the commit), or undo with the exact inverse `sed`. Before restoring, `git diff --stat` should show only the mutant line.
- Check: after the restore, `git diff HEAD --stat` is empty (change committed) and the test passes.

**Lesson:** `var(--name,fallback)` hides typos. If `--name` was never defined, the browser silently uses the fallback, so nothing looks broken. A token lint that flags raw values inside `var()` fallbacks found `var(--mute,#999)` (meant `--muted`) during #217.

## Lesson: read "last seen" before the code that marks it seen (#257, 2026-12-13)
- What: to open an issue at the oldest unread message I need the old read marker, but `open_` marks the issue seen as its very first step. Reading the marker anywhere later in the function gets the new value, so nothing ever looks unread. No error, the feature just silently does nothing.
- How: capture the old marker (`UNR=unr(n)`) on the line before `seen(n)` and keep it in a variable across the page loads that follow; the mark-read logic itself stays unchanged.
- Check: the CI browser test opens an issue with an old marker and expects that message under the header. The mutant that reads the marker after `seen(n)` failed both unread cases (opened at the bottom); the "nothing unread" case still passed, as it should.
- Pattern: the app JS is wrapped in `(function(){...})()`, so tests cannot call its helpers. To unit-test a pure helper, fetch app.js, cut out the function text with a regex, and evaluate it on a blank page (no app CSP, no app state).

**Lesson: "near-identical" style merges can break layout (#217).** Merging the chat label's 0.7em into the 0.75em token added about 3px to the header. On a 390px phone that wrapped "Claude todo" to two lines, and the taller header covered the thread's back button. Unit tests passed, but the CI screenshot run failed (`#close` click timeout). Check: never treat a visual refactor as done until the screenshot job is green. Keep the old value as its own token when a merged value sits in a tight row.

**Lesson: visual checks that run only after the push land bugs on main (#217 self-review).** #217 took 3 ships. Two were refused before any push: a wrong RCA line format, and an edit made while the ship ran. One pushed a header bug that only the CI screenshot job could see. Root cause: no screenshot run before the push. Until that exists, ship a visual change on its own, then wait for take-screenshots to pass before building on it.

**Lesson: a worker's name is not a GitHub login (#257).** I wrote "@claude2" in a PR comment to the local worker. GitHub has a real user with that login, so a stranger got a notification; editing the comment later does not take it back. Address workers by name without "@". A tool guard is better than memory: `secretary say` should refuse a bare `@name` that is not on an allow-list.

**Lesson: add shared code at the end of a script, not the start (#220).** I prepended the link-menu code to the app's scripts; a test that reads the first 80 bytes of chat.js for its embed check then failed. Function declarations are hoisted, so code inserted just before the closing `})();` works the same and leaves the page's own start where other checks expect it. Check: run the whole suite, not only the new tests.

**Lesson: joining JS strings needs a statement break (#220).** I glued the link-menu code onto app.js right after `})`. The result read `})var LK=0`, a syntax error, so the whole app stopped loading in CI. This server has no JS engine, so the Python tests only matched text and passed. Fix: insert `;` plus a newline at every join, and add a test for the join (LK7). Check: CI take-screenshots records page errors; the local suite cannot.

**Lesson: a queue test must clear the queue first (#274).** My test called `secretary next` to get its item, but an earlier test had left its own item open, so `next` returned that one. The "refused" check then passed for the wrong reason. Fix: close leftover items before adding yours. Check: a test should fail when the feature is removed (mutant), and also when it uses the wrong input; read what the test actually acted on.

**Lesson (#238): a "convenient default" identity is an open door.** With no names file, the comms app called every device "user1", so any VPN device could edit the user's messages. Unknown must mean the least-trusted name ("guest"), and the guest check goes before any API call. Then give the test environment its own explicit map (127.0.0.1=user1) so old tests keep their meaning instead of leaning on the default.

**Lesson (#238): check a backup against the scanner before adding it.** The names files hold names and private addresses; adding them to the scanned config list would have made the full scan block the WHOLE nightly snapshot (exit 3). Run the scanner on the candidate file first (count hits only, never print them), then pick the matching section (here: secrets-only, like the private wiki).

**Lesson (#275): a refusal the user can't see is a broken button.** Resume refused while a ship ran, but wrote the reason only to stderr, which the app never reads. The user tapped Resume twice and saw nothing happen. Every outcome of an action started from the app, refusals included, must go where the app looks (here, the status file). Better still, don't refuse: queue the action and say so ("resume queued").

**Lesson (#275): an emergency stop must not outlive the emergency.** A Stop-all set a switch that only a human could clear, and its Resume path had a gap. A worker sat idle for over an hour. Any kill switch needs a tested way back, and an alarm when it has been on a long time.

**Lesson (#238): tightening a default breaks the test fixtures that relied on it.** After names failed closed, the screenshot run had no names map, so its browser became a guest and every edit got a 400. When a change removes a default, grep the test setups for places that leaned on it.

**Lesson (#274): read `$?` right after the command.** A `$?` inside a check string that runs later (eval) reads the exit code of whatever ran last, not the command under test. Capture `rc=$?` on the same line.

## Lesson: a stuck row can idle a worker (#275, 2026-12-13)
The router counted a PR row stuck after its fix limit as "busy", so claude2 got no card for 96 min. Count only live work as busy, cap waiting PRs, and alarm on idle time: a scheduler with no "why is it idle" signal fails silently.

## Lesson: newest-wins status hides real progress (#275)
The router rewrote a placeholder status line every tick; the app shows the newest line, so the worker's own lines never showed. A refresher must copy the worker's fresh line, not overwrite it.

## Lesson: fixture names must match fixture authors
The screenshot test named the browser "user" but the fixture comments were by "user1", so "edit your own message" got 400. Derive test identities from the fixture data.

## Lesson: a manual shortcut can skip a pipeline step (#275)
Cards labelled worker-ok by hand never got an L1 Brief: the dispatcher only looked at unlabelled cards, and route-start refuses a card with no Plan or Brief. Key each step on the thing it produces (a Brief exists), not on a flag another path can also set (the label).

**Lesson (2026-12-13, #275): generalize before you clone.** Before adding worker 3 and 4, grep every tool for the hardcoded first name (`grep -c claude2`). Most tools already took a name; the gaps were one script (the exam) and a missing test with three workers. A three-worker test plus a mutant (router uses only the first worker) proves the scale-out before any account exists.

**Lesson (2026-12-13): write root plans with a file tool, not a shell heredoc.** A plan that contains `rm` inside `sh -c '...'` trips the shell safety check even though it is only text. Write the plan file directly, and prefer steps that need no temp file (validate the pinned root-owned copy in place).

## Lesson: clearing a stuck row re-runs the work (#275)
I deleted a stuck route row for #257 by hand; the router saw a free card and started it again, so claude2 opened a second PR for the same card. A dispatcher must look for existing output (an open PR on the worker's branch) before starting, and adopt it as "review" instead. Test: an open PR -> no new run; a closed PR -> normal start.

## Lesson: a blocked worker flags the manager, not the user (#275)
A worker ending with "FLAG: ..." is recorded in worker-flags.jsonl for the manager, the card loses worker-ok and goes back to Queued. The manager fixes it or escalates. Check the flag before the PR, or a worker that opened a half PR and then got stuck looks like normal review work.



## Lesson: a cap can hide the case under test (#275)
A test that "labelled card 5 is not sent" passed even with the filter removed: the run sends at most 2 cards, and card 5 sorted third, so it was never sent either way. The mutation run caught it. Fix: give the case under test the top priority, so only the code under test can keep it out. Rule: when a limit (per-run cap, page size, timeout) is in play, make the tested item one the limit would pick; then break the code and watch the test fail.

## Lesson: a Now card may be a worker's, not mine (#275)
The Stop hook's self-check said "Now card #265 has no job running, clear it". I moved it to Queued, but claude2 was running #265 (routes.db, state running); `board sync-now` put it back. Check: before moving a Now card, look up the card in routes.db. Fix: the self-check should read the router state too (noted for the alarm phases).

Follow-up 2026-12-13: it happened again with #276 (twice in one session), so a lesson alone was not enough. Interim: stop rules 02 and 06 now accept a reply that names the owning Claude. Real fix: #297 (the snapshot shows each card's owner, so the judge checks instead of trusting). **Lesson:** when the same false alarm comes back, fix the check, not just the notes.

## Lesson: "half an inch" and "2 points" in CSS (#266)
CSS `in` and `pt` are fixed CSS lengths, not ruler units: 1in = 96px, 1pt = 1/72in = 4/3 px (W3C CSS Values 3, absolute lengths: https://www.w3.org/TR/css-values-3/#absolute-lengths). On a phone 0.5in is 48 CSS px, close to but not exactly half a physical inch. Gotcha: if an element's position is in `em` (`bottom:1.5em`), raising that element's font size also moves it. Put the bigger font on its children (`#totop>*`) so the offset stays exactly what was asked. Gotcha 2: a `<button>` does not inherit the page font; browsers give it their own default (13.33px in Chromium), so `em` inside it is not the body `em`. Test: measure the gap and the sizes in a browser against the element's own computed font size (the first CI run measured against the body font and failed), then break the rule and watch it fail.

**Lesson (#267): a rename guard must strip identifiers before it looks for the old word.** "L1" was both a level name and a test-case ID (`check "L1 ..."`), an env var (`L1=`), and part of paths (`l1-support`). A plain `grep -w L1` flagged ~100 lines, most harmless; a narrow phrase list ("L1 = Sonnet") would miss new wording. What worked: remove the identifier forms with `sed` first (`$L1`, `L1=`, `L1_X`, `L1-x`), drop history files and named exceptions, then `grep -w` what is left. Check: the guard caught a comment the rename regex missed, and my own new CI comment.

**Lesson (#267): a `while read` loop over a test list stops early if a test reads stdin.** The first test that read stdin swallowed the rest of the list: 94 commands, 12 results, no error. Run each with `</dev/null`. Check: count the result lines against the list.

**Lesson (#262): an alarm that fires on planned changes trains people to ignore it.** The sudo audit raised an ALERT for a sudoers file that the gsu plan had listed and whose hash matched. It was a false positive, and if that happens every time, the real alarm gets ignored too. Fix the rule, not the reader: a planned install with a matching hash is "changed (planned, sha OK)", and a mismatch still alerts (card #279). Check: a mutation test with a wrong hash must still raise the ALERT.

**Lesson (#262): make account setup a script with its own verify lines.** Setting up claude2 by hand took many steps spread over days; claude3/4 took one command each (`tools/setup-worker-account`), ending in OK/FAIL per check. Test it against a fake HOME (`RUN="env HOME=..."`) and break each check once (mutations) so a check that can never fail is caught.

**Lesson (#265): "darker shade" is a light-mode idea.** A shadow darker than the card disappears on a dark page. Pick the shadow per mode and test it against the page background (3:1, WCAG 1.4.11), not against your intent. Compute the ratios before choosing colors (see #236).

**Lesson (#265): `exit` inside an eval'd check ends the whole suite.** The test helper runs each check with `eval` in the main shell, so a loop with `|| exit 1` would stop every later test on its first failure. Wrap such a loop in `( ... )`.


**Lesson:** A test suite that binds a fixed port (18089) fails at random once several users run it on the same machine: the runs reach each other's servers, giving 403s, empty curl results ("000"), and failure counts that change every run (236, 159, 166). The same suite on a private port passed 454/0. Before blaming the code, check whether another copy runs at the same time (`ps -eo user,args`). Tests should pick a free port at run time (#298).


## Lesson: a z-index tie is broken by page order, so check who comes after (#269)
Two positioned elements with the same z-index in the same stacking context paint in document order: the later one is on top (CSS 2.1 Appendix E, painting order: https://www.w3.org/TR/CSS21/zindex.html). The new issue sheet (z-index 10) hid under the title bar that conversation view pins at z-index 11. Raising the sheet to 11 fixed it, but the script appended the sheet after the "?" button (also 11), so "?" would have gone under it. Fix: raise the z-index and append the sheet first. Test for "can the user tap it": probe points inside the button with `document.elementFromPoint` (not the exact corners: rounded corners fall outside the hit area), and make the covering bar tall (largest text size) so a partial overlap cannot slip by at the center.

**Lesson: a marker is a contract; change its readers before its writers (#276).** "[claude]" at the start of a comment is how five tools tell Claude from the user (secretary collect, board news, comms app, route-start, L2 triage). Posting "[router]" or "[L2]" instead, without teaching those readers first, makes each of them see the user talking: the secretary would queue my own notes as user items and the board would move cards back to Now. Check: `grep -rn '\[claude\]' tools modules` before changing what a writer posts; ship the readers (with a test per reader) in the same PR or earlier, the writer switch after.

**Lesson: a UI test must only touch what the page is sure to show (#276).** The comms-app screenshot step #184 clicked the react button on fake comment "c0", but a thread shows only its newest 5 messages; c0 appeared only when a scroll-to-top race loaded earlier ones. Result: a 30 s timeout on some CI runs, main included, blamed on unrelated PRs. Check: before blaming a PR for a red check, search recent runs on main for the same error (`gh run list`, then `gh run view ID --log-failed`).

**Lesson (#278): `merge=union` stops conflicts in append-only files, but only locally, and it eats the blank line.** In `.gitattributes`, `FILE merge=union` tells git to keep both sides' lines instead of writing conflict markers ([gitattributes, built-in merge drivers](https://git-scm.com/docs/gitattributes)). It works for `git merge`, `git rebase` and `git merge-tree` (checked with git 2.52). Two gotchas. (1) GitHub's PR page ignores repo `.gitattributes` and still says "conflicts" ([community discussion 9288](https://github.com/orgs/community/discussions/9288), open since 2021); the win is that a local rebase then needs no hand edits. (2) Both sides append "blank line + entry"; git sees the blank line as common and keeps it once, so the two new paragraphs end up glued into one. Only use union where that is harmless or checked: `tests/test_union_merge.sh` flags a lesson glued to another. Check: the test's control file without the attribute must still conflict, or the test proves nothing.

## Lesson: a guard's list must come from the trusted tree, and a mutant shows the missing test (#285)
A check that decides "may this PR merge itself" must read its rules from main, never from the PR: else the PR edits the list it is judged by. tools/check-protected-paths reads .github/CODEOWNERS next to itself, the same way review-worker-pr reads its rubric. It also fails closed: an unparsable line or empty list exits 2, which means "do not merge". Second point: the first mutation run had a survivor. Dropping the "/dir also covers its files" rule passed every test, because the real list only uses "/dir/". A surviving mutant is a missing test, not a lucky pass: add the case (here, a temp CODEOWNERS with "/a/dir"), then rerun the mutant to see it die. Third: a test helper that calls a tool reading stdin must pass `</dev/null`, or the "no input" case hangs forever.

**Lesson: check-then-act on a PR needs the head pinned (#286).** A tool that checks CI, paths and a review and then merges has a race: a push between the checks and the merge lands a commit nobody checked. Read `headRefOid` once, before the first gate, and merge with `gh pr merge --match-head-commit SHA`; GitHub refuses the merge if the head moved (`gh pr merge --help`). Two more gh gotchas from the same tool: `gh pr checks` exits non-zero for failed or pending checks, so judge its `--json name,bucket` output instead of the exit code, and treat an empty list as "not green"; `gh api --paginate` prints one JSON document per page, so add `--slurp` to parse it as one list (`gh api --help`).

**Lesson: a format check must know every format the file uses (#286).** The union-merge glue check (#278) only counted paragraphs that start with `**Lesson`. Entry #285 starts with a `## Lesson` heading, so when a rebase glued the #286 lesson under it, the check stayed green and the two rendered as one paragraph. Fix: treat `## ... Lesson` headings as entry starts too. Check: run the test on the broken file first and see it fail, then fix the file and see it pass.

**Lesson: `tools/board add` makes a new issue; it never tracks an existing one (#299).** `board add Queued 299` created issue #300 titled "299". An issue made with `gh issue create` is not on the board until `gh project item-add PROJECT --owner OWNER --url ISSUE_URL`; then `board move N Queued`. Check: read the usage line (`tools/board 2>&1 | head`) before using a subcommand for the first time.

**Lesson: a /proc scan sees every user (2026-12-13).** "Is a Claude running?" looped over /proc by process name only, so a worker user's `claude setup-token` blocked my own restart for 2h25m. Any process check on a multi-user box must also filter by owner (`stat -c %u /proc/PID`).

**Lesson: a cap that waits on one reviewer turns a reviewer outage into a worker outage (#303).** The router gives a worker no new card while 3 of its PRs wait for my review. When I was down (12:49-15:14), claude2 idled from 13:26 on, and the log said so 33 times without anyone reading it. Any gate that depends on one actor needs either a second path (workers self-merge, PR 25) or an alarm when that actor is gone. Check: for each "wait for X" in the router, ask "what happens if X is dead for 2 h?"

**Lesson: a GitHub cron is a hint, not a clock (#303).** check-heartbeat.yml says `17 */3 * * *`, but `gh run list -w check-heartbeat.yml` showed about two runs a day, with no run during the 2 h 25 min outage. GitHub may delay or drop scheduled runs ([docs](https://docs.github.com/en/actions/writing-workflows/choosing-when-your-workflow-runs/events-that-trigger-workflows#schedule)). Use it only for "the whole server is gone"; anything the server can see itself (a dead session) gets an on-server timer. Check: compare the run list with the cron line before trusting an alarm.

**Lesson: a background holder in a test must not keep the output pipe (#304).** The test held the Claude lock with `flock LOCK sleep 600 &`. `kill $!` killed flock, but its child `sleep` lived on with the script's stdout, so `bash test.sh | tail` waited for EOF until the 2-min tool timeout. Fix: `( exec 9>LOCK; flock 9; exec sleep 600 ) >/dev/null 2>&1 &`: the sleep itself owns the lock fd, `$!` is the sleep, and no pipe stays open; also kill it in the EXIT trap. Second gotcha, same card: `pkill -f "sleep 600"` killed my own shell, because its command line contained that text. Check: `pgrep -a` first, or match with `-x sleep`.

**Lesson: `exec` cannot run a shell function (#305).** `exec tm attach` (tm is a function that adds `-L SOCKET`) failed with "exec: tm: not found": `exec` replaces the shell with a program found on PATH, and functions only exist inside the shell ([POSIX exec](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html#exec)). Spell out the real command in each branch. It was only caught because a test ran the attach on a fake terminal (`script -qc`); a non-terminal test skipped that branch. Check: every branch that only runs on a terminal needs a `script` test.

**Lesson: before planning a service on top of a vendor, read who may log in, not just the price (#235).** A "we host Claude for you" idea depends on one line in Anthropic's docs: customers "may not pay for, resell, or intermediate Claude usage on their end users' behalf", and Pro/Max/Ultra logins are for the plan buyer ([legal and compliance](https://code.claude.com/docs/en/legal-and-compliance)). That one line rules out hosting without Anthropic's approval and shapes the whole offer (decision 0055): the customer signs in themselves, we never hold their login. Check: for any business plan built on a third-party service, find the terms sentence on resale and credential sharing and quote it in the decision record before choosing.

**Lesson: fixtures on round numbers hide off-by-one bugs (#237).** The calendar tests passed, and then passed again with ceil swapped for floor in the run-count math: every fixture job ran exactly on a minute boundary, so (slot start - first run) / period was always a whole number, and floor and ceil gave the same result. Adding one job that runs at :30 s made the mutant fail 3 tests. Check: give at least one fixture value that is off the grid (time, size, offset), then mutate the rounding and watch a test go red.

**Lesson: when a cache gains a tag, let a stale copy fail toward the old behaviour (#307).** board-snapshot.txt is rewritten from the board every 15 min, but patched in between by `snapshot_set` after each move. The new `{worker-ok}` tag makes the Stop hook skip a card. If a patch kept an old tag after the label was removed, the hook would hide a manager card for up to 15 min (silent miss). So the patch drops the tag: the worst case is one extra block until the next refresh, which is today's behaviour. Check: for each new field in a cache, ask "if this is stale, which way does it fail?" and pick the side that is loud, not silent.

**Lesson: test a shared control on every page it appears, in both axes (#217).** The chat button had a "lined up" test since #215, but only for height and vertical center, and only on the list. On sub-pages the same centered flex group held one icon, so it floated mid-row and no test noticed. A layout rule like `justify-content:center` looks right with three items and wrong with one. Check: loop the browser check over every page (take-screenshots.py already loops the sub-pages), and assert the horizontal spot too. No browser on the server? The CI screenshots are one command away: `gh run download RUN_ID -n comms-app-screenshots`.

**Lesson: a review cap turns the manager into the bottleneck, so stop and wake logic must count waiting reviews (#312).** Each worker takes no new card while 3 of its PRs wait for my review. I stopped with WAITING, the worker sat idle at its cap, and the wake timer only watched the message queue, so both stayed idle until the user noticed. Any limit that waits on a person (or on me) is work for that person: the Stop hook must refuse to stop while that work exists, and the wake timer must watch it too. Check: for every "wait for X" rule in a pipeline, name the thing that wakes X, and test it with a fake waiting item.

**Lesson: copying a merged file live overwrites local-only edits to it.** I appended a lesson to wiki/lessons.md locally, then copied PR 29's lessons.md from main over it, and the lesson vanished. Check: before copying, `diff` the live file with main's base version; if the live file has lines main lacks, merge, do not overwrite.

**Lesson: never push to a worker's branch while it may be working on it (#224).** I rebased claude2's PR 30 to unblock a merge; claude2 was fixing the same conflict, its push was refused, and it had to stop and flag me. Its fix was also better (it kept a blank line my clean rebase dropped). Check: a conflicting worker PR goes back to the worker with one comment; the manager only merges.

**Lesson: a hash-based stagger needs a collision check (#224).** Spreading checks over a period with `crc32(name) mod 15` looked fair, but with only three checks two landed on the same minute: 15 slots and few names collide often (birthday problem). Fix: start at the hash, then take the next minute no earlier check of that period holds. Check: print every check's slot (`--list`) and look for duplicates before trusting a stagger; a test with two names known to collide keeps it fixed. Second gotcha from the same card: a subprocess timeout must kill the process group (`start_new_session=True` plus `os.killpg`). `Popen.kill()` only kills the shell; its background child keeps the output pipe open, so `communicate()` still waits for it (the mutant took the full 30 s).

### Lesson (#260): measure rules before pruning
Count bytes (`wc -c`) of every always-loaded file first. Most of the weight sat in files a worker cannot edit (global rules, protected stop rules), so a worker PR can only trim the repo file and write proposals.

**Lesson: a manual "do it now" button should poke the timer's own job with a request file, not get a second code path (#313).** The Wake button could have typed into tmux straight from the app. Instead the app writes `wake-request` and starts `claude-wake.service` (the unit the timer runs), and the wake script reads the file. So the button gets every guard the timer already has for free: Stop all, the idle check, "the user is typing", the Enter-retry, the log. Make the request file one-shot and time-limited (read and removed each run, ignored when over 10 min old), so a tap that finds Claude busy cannot fire hours later. Check: write the request while busy, run the job, then make Claude idle and run it again: nothing may be typed (test W3).

**Lesson: in a long shared browser test, change fake data in place, never reload mid-way (#313).** take-screenshots.py runs one page through dozens of checks in order. My new Wake check reloaded the page to pick up a faked /api/status; the reload dropped the long card list an earlier step had built, so four later scroll checks failed ("page too short to scroll") and one click hit an overlapping element. Calling the page's own `cstat()` failed too: app.js is not global, so `window.cstat` was the `#cstat` div. Fix: route the fake answer and wait for the app's own 5 s poll to redraw (`wait_for_selector(..., timeout=15000)`), then unroute and wait for the real view to return. Check: after a new block, the checks that follow it still pass in CI; when one fails, look at its screenshot first.

**Lesson: prove a hand-off with the real receiver on a throwaway store, not a fake that logs argv (#282).** A fake `secretary` that writes its arguments to a file proves the app called it, not that the item lands where the card says ("queued first"). The browser test now points the app at the real `tools/secretary` through a tiny wrapper that sets a temp `SECRETARY_DB` and no GitHub (`GH=/bin/false`), queues an older item first, taps Focus, then runs `secretary next` and expects the focus item. Check: for any "A hands work to B" feature, find B's offline switches (DB path, repo, network command) and drive it for real in the test. Second gotcha from the same card: older tests pin exact CSS strings, so add a new rule (`@media ...{.focb.busy{...}}`) rather than editing a pinned one, and edit a pinned string only when reusing a shared rule is the point (then update that test in the same PR).
