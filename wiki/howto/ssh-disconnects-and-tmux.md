# SSH disconnects, tmux, and resuming Claude
<!-- Index: SSH disconnects, tmux, and resuming Claude -->

Checked 2026-12-05 on AlmaLinux 10.2, Claude Code 2.1.337.

## Symptom

An idle SSH session dropped. On reconnect, the old Claude was gone from view.

## Diagnose: did the server drop you?

```
# is the old session still listed?
loginctl list-sessions
# same, by terminal
who
```

If the old session is still listed, **the server did not disconnect you**. The connection
was cut on the client or network side (SSH client idle timeout, home router, firewall), and
the server has not noticed.

Server-side settings that could cause idle logouts, and what we found:

| Where | Setting | Found |
|---|---|---|
| `/etc/ssh/sshd_config` | `ClientAliveInterval` / `ClientAliveCountMax` | commented out (defaults: 0 = off, 3) |
| Shell | `TMOUT` | not set |
| systemd-logind | `StopIdleSessionUSec` | infinity |

Effective sshd settings, including drop-ins: `sudo sshd -T | grep -i clientalive`.
Reference: https://man.openbsd.org/sshd_config#ClientAliveInterval

## Fix: client keepalive

On your own computer, in `~/.ssh/config`:

```
Host *
    ServerAliveInterval 60
```

The client sends a small message every 60 seconds, so routers do not drop the idle connection.

Server side instead (no change on each device): `sh enable-ssh-key-only-login.sh harden`
sets `ClientAliveInterval 60` (2026-12-06). The server then sends the small message, which
keeps router state alive too, and drops a dead connection after about 3 minutes.
Reference: https://man.openbsd.org/sshd_config#ClientAliveInterval

## You cannot rejoin a dropped SSH session

Its programs keep running with nowhere to send output. Two remedies:

- **Resume the Claude conversation** (from disk, as a new process):
  `claude -c` (most recent in this folder) or `claude -r` (pick one).
  Source: `claude --help`. Stop the old process first (`ps -u $USER -o pid,tty,cmd | grep claude`).
- **Use tmux from now on.** It keeps the terminal alive on the server:

```
# start, then run claude inside
tmux new -s main
# after reconnecting
tmux attach -t main
# detach on purpose: Ctrl+b then d
```

For the manager Claude (continuous work) do not start `claude` in tmux by hand: run `start-work` instead. It takes the watchdog's lock and session `work`, so the watchdog and the manager-down alarm see it (#305, [README](../../modules/claude/continuous-work/README.md)).

To rejoin it after a drop, type `ta` (same as `ta 1`, runs `tmux attach -t work`). Workers have no tmux session, they run headless tasks: `ta N` follows worker N's log (`tail -f` of `as-claudeN.log` in the state dir) instead (#3333).
