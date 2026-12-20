# Plan: fresh restarts, self-review, sudo windows
<!-- Index: Fresh restarts, self-review, sudo windows || (old name; now "gsu run", see 0030) -->

Date: 2026-12-06. Status: building: part 3 left (twice-daily review-claude-environment.sh not built; partly covered by health-checks and daily-reflection, so maybe superseded). Parts 1, 2, 4 built (write-session-state.py, restart-claude-work.sh, sudo-window module). Audited 2026-12-16. Was: agreed with the user (answers 1-3, 2026-12-06). Builds on
`plans/continuous-work.md`. Build order = the numbered parts; each is tested and logged
before the next.

## 1. Readable session state (port context-reset's transcript parser)

- Port the parser from the user's `context-reset` (`new_session.py`: `_tail_lines`,
  `_parse_and_render_tail`): read the last ~500 transcript lines backwards, keep user
  messages, Claude's text and one-line tool summaries; drop noise (tool output bodies,
  system reminders, boilerplate). Cap ~8K tokens.
- New script `write-session-state.py`: renders the current transcript tail to
  `~/.local/state/claude-setup/session-state.md`.
- Tests: on synthetic transcripts (each record type), on a real transcript (size limit,
  no secrets pattern, readable), deliberate break.

## 2. Fresh sessions instead of `--continue`

- User: `--continue` "keeps context bloated and is fragile".
- Before a planned restart Claude writes `handoff.md` (its own notes) and runs
  `write-session-state.py`. The watchdog starts a **fresh** `cl` with a short prompt.
- The start hook shows, in order: handoff (notes), session state (what happened), facts,
  todo "Now". Total under 10,000 characters (hook limit): handoff 4K, state 4K, rest 2K.
- `restart-claude-work.sh`: write state, then end this Claude; the watchdog starts the
  fresh one within 5 min (or at once: it runs the start script itself after the old one
  exits). No sudo needed.
- Test: a real restart of this session (user already OK'd restarts). Check the new
  session names the right next task with no help.

## 3. Twice-daily self-review (timer, no Claude needed to run it)

`review-claude-environment.sh`, 08:00 and 20:00 UTC, checks and writes
`~/.local/state/claude-setup/review-latest.md` (problems first):
- hooks: Stop/SessionStart entries in settings.json point to existing files; hook log has
  recent entries; no ERROR lines since the last review; blocks vs allows ratio.
- timers: claude-work, save-personal-configs, (later) sudo-audit: enabled, last result ok.
- watchdog: alert file, back-off, restarts since last review.
- state files: handoff left unread for > 1 day; pause file.
- system: free memory, disk, reboot needed, failed systemd units.
The start hook shows "last review: N problems" and the top problems; the stop message
already says to take the next task, and a review problem becomes one.

## 4. Sudo windows (decision 0013 options B + D, user approved)

Flow, every time:
1. **Sudo plan first:** Claude writes `~/.local/state/claude-setup/sudo-plan.md`: why, the
   exact commands, expected result, how to undo.
2. **Grant:** user runs `sudo sh grant-claude-sudo.sh` (password once). It shows the plan,
   asks "yes", then writes `/etc/sudoers.d/90-claude-temp` (checked with `visudo -cf`
   before it is moved into place) and schedules its removal after 5 minutes
   (`systemd-run --on-active=5min`, AccuracySec=1s), plus a removal at boot in case of a
   reboot inside the window.
3. **Log:** sudoers `log_output`-style I/O logging is not needed; sudo already logs every
   command to the journal. The grant adds `Defaults:USER log_subcmds`? (**UNVERIFIED**:
   check the sudoers man page before using.)
4. **Audit after the window** (root, scheduled by the grant): lists every sudo command in
   the window from the journal, compares with the plan, checks for new files in
   `/etc/sudoers.d/`, changes to `authorized_keys`, new users; writes a report readable by
   Claude and the user; any surprise becomes an ALERT shown by the start hook.
- Fixed scripts (option B) for routine actions come after the window flow works.
- Rules for Claude during a window: no web/Reddit reading; only the planned commands; stop
  and write a new plan if something unplanned is needed.

## 5. Real tests

- Restart without reboot (part 2).
- Sudo window: plan "apply updates + reboot"; user grants; Claude runs the plan, writes the
  handoff, reboots; the watchdog starts a fresh session after boot; it verifies the updates
  and the audit report.
