# Reap worker processes orphaned by timed-out Bash calls (#810)
<!-- Index: Reap worker processes orphaned by timed-out Bash calls (#810) -->

What: `tools/reap-worker-orphans` stops worker processes that lost their parent while a route runs. Claude Code starts each Bash tool command in its own session; when the call times out, the command keeps running, re-parented to the manager account's `systemd --user` (a subreaper) or to pid 1. Nothing else stops it. Seen 2026-12-16: a shellcheck run held 400 MB for 33 min with swap full (#809, #810). #809 covers the route-end case; this covers a live route.

Rules (full list in the tool's header): a process of a local worker whose parent is pid 1 or another account's `systemd --user`, at least `ORPHAN_MIN_AGE` (600) s old, not in a live route leader's session, and not `systemd`, `(sd-pam)`, or podman's `catatonit` (pause process), `conmon` (container monitor) and rootless network helpers (`pasta`, `pasta.avx2`, `slirp4netns`, `rootlessport`, `rootlessport-ch`, `aardvark-dns`). Podman double-forks those on purpose, so on this server every worker's `catatonit -P` sits under the manager's `systemd --user`, just like a real orphan (found by a dry run, 2026-12-16). Any new podman helper that runs detached needs a `KEEP` entry in the tool (its `comm`, cut at 15 chars), or a long container loses it; check with `--dry-run` while a worker container runs. Children of the worker's own `systemd --user` (dbus-broker, podman catatonit, user services) are never touched. The orphan and its descendants get TERM as the worker (`tools/as-worker WORKER reap-orphans kill`), then KILL after 10 s.

Second rule, runs with no Now card (#1669, part of #1420): a live route leader (`as-worker WORKER route-N`, N a number) older than `NOCARD_MIN_AGE` (900 s; the Now column lags the task lines) whose card N has no row with status `Now` in `tools/board cards-json` is stopped with `tools/route-stop` (group, scope, orphans). It prints `no-card-stop stopped WORKER card #N pid P ...` and writes a history row `"kind": "nocard-stop"`. It fails open: if the board read fails, is not JSON, or lists no Now card at all, nothing is stopped. `split-N` runs are left alone. Risk: a card that moves to Verify while its worker still finishes loses the run after 900 s; raise `NOCARD_MIN_AGE` if that shows. `--dry-run` shows what it would stop. Env: `REAP_BOARD_CMD`, `REAP_ROUTE_STOP`, `NOCARD_MIN_AGE`.

Turn it on (manager account):
1. Look first: `tools/reap-worker-orphans --dry-run` prints what it would stop, changes nothing.
2. Add `REAP_ORPHANS_ENABLED=1` to `~/.config/claude-setup/claude-wake.env`. Each `claude-wake.timer` tick then runs it once after the router (only with `ROUTE_ENABLED=1`). A failure is logged ("orphan reap failed") and never stops the tick.

Check it worked: each reap is one line in `claude-work.log` ("reap-worker-orphans: stopped claude3 pid ...") and one row with `"kind": "orphan-reap"` in `router-history.jsonl` (worker, pid, age, RSS, command cut to 80 chars).

Off again: remove the line from `claude-wake.env`.
