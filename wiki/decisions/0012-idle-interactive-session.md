# 0012 An idle interactive Claude gives way to unattended work
<!-- Index: 0012 An idle interactive Claude gives way to unattended work -->

Date: 2026-12-06. Status: accepted (user: option A, 30 minutes). Build with the GitHub
automation (`integrations/github`), when unattended runs exist.

## Context

Only one Claude runs at a time (memory: 451 MiB RAM), enforced by a lock file
(`tools/cl`, `tools/claude-unattended`). An interactive session left open (for example after
a silent SSH drop, as on 2026-12-05) keeps the lock, so unattended runs only log `SKIPPED`.
User: "i dont want work to be stopped".

## Signals for "idle" (all must hold)

1. Hook state: Claude Code hooks write `busy` on `UserPromptSubmit` ("when a prompt is
   submitted") and `idle` with a time on `Stop` ("when Claude finishes responding");
   `SessionEnd` clears it. Source: https://code.claude.com/docs/en/hooks (read 2026-12-06).
   The hook state has said `idle` for 30+ minutes.
2. The session transcript (user's idea) has not changed for 30+ minutes. Not enough alone:
   one long command writes nothing until it ends.
3. No tool is running: no child processes under the Claude process.

## Options

- **A (chosen): close the idle session** after 30 minutes, run the unattended work, post a
  note in GitHub. Nothing is lost: `cl` (`claude --continue`) resumes the conversation; at
  most an unsent draft is lost.
- B: never close it; only alert in GitHub that work is waiting.

## Rules

- A busy Claude is never touched, whatever the timers say.
- Close gently (normal termination), log it, and post the note.
- Tests: busy session untouched; idle 30 min closed and resumable with `cl`; long-running
  tool (no transcript writes) counts as busy; deliberate break of each signal.

## Related

Fewer stale sessions in the first place: sshd keepalive (`ClientAliveInterval`, decision
0008 extras) and tmux (`wiki/howto/ssh-disconnects-and-tmux.md`).
