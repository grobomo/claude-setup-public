# Plan: continuous work module (`modules/claude/continuous-work`)
<!-- Index: Continuous work module -->

Status: done 2026-12-07 (parts 1-5 built: hooks, handoff, autostart and watchdog, narrow sudo per decision 0013, restart at large context). Plan dated 2026-12-06; step 4 was the user's call.

Goal: Claude keeps working on agreed tasks on its own, survives SSH drops, reboots and
crashes, and the user can always see what it is doing and interrupt it.

## Parts (build in this order, each tested before the next)

1. **Directives (exists as `work-hooks`; move into this module).** Stop hook = keep going;
   SessionStart hook = facts. Add: "read the handoff first" when a handoff file exists.
2. **Handoff file** (`~/.local/state/claude-setup/handoff.md`, not in git): written by
   Claude before a planned restart or reboot: what was being done, what to verify next.
   The start hook prints it (max 10,000 chars) and archives it once read.
3. **Autostart + watchdog** (systemd user units; linger is on, so they run without a login):
   - `claude-work.service`: at boot, start a tmux session `work` running
     `claude --continue` with a short prompt ("Session restarted: read the handoff").
   - `claude-work-watchdog.timer` (every 5 min): if no Claude is running and the lock is
     free, start the service again. Never touches a running Claude (decision 0012 covers
     idle handover later).
   - User: `tmux attach -t work` (short alias `w`) to watch or take over; detach with
     Ctrl-b d leaves it running.
4. **Privileged actions (security boundary: user decides).** Claude has no sudo (0002).
   Proposal (decision 0013): passwordless sudo for a few fixed, root-owned scripts only
   (copies in `/usr/local/sbin`, not writable by the user, no free-form arguments):
   apply updates, run the CIS scan, reboot with a handoff. Never general sudo.
5. **Context trimming at logical breaks** (user idea, todo): write notes + handoff, exit,
   the watchdog starts a fresh session that reads the handoff. Depends on 1-3.

## Tests (per part)

- Hooks: existing 11 tests + handoff shown once, then archived.
- Units: run in the real user manager with a stub instead of `claude` (no RAM cost): service
  starts the stub in tmux; killing the stub -> watchdog restarts it within one tick; a
  running "interactive" stub holding the lock -> watchdog does nothing. Deliberate breaks.
  (Lesson 10: `systemd-analyze --user verify` only with a scratch `XDG_RUNTIME_DIR`.)
- Reboot: first real test is the updates reboot, with a handoff written beforehand.

## Risks

- Two Claudes at once (RAM): the watchdog checks the lock and process list first.
- A crash loop: watchdog backs off after 3 restarts in an hour and writes an alert file
  (shown by the start hook; later a GitHub issue).
- Usage limits: a session that stops on a limit looks dead; the watchdog restarts it, it
  hits the limit again. Back-off covers it; StopFailure hook can record the reason.
