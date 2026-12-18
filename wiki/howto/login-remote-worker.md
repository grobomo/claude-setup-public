# Log in a remote worker (VPS2 steps 4-5, #468)
<!-- Index: Log in a remote worker (VPS2) || (#468; stop/resume step, #631), [gsu plan for claude5](howto/gsu-login-vps2-claude5.plan.md) -->

`tools/login-remote-worker HOST USER` sets up and logs in one worker account on a remote host, for example `vps2 claude5`. Plan: [vps2-workers.md](../plans/vps2-workers.md) steps 4-5.

## What it does
1. Checks the host answers, the user exists, both root-owned login scripts are installed (role `vps_remote_workers`) and `claude` is on the worker's PATH.
2. Runs `tools/setup-worker-account USER` on the host: gh binary (sha256 checked), status hook, clone, git identity. Each command goes `ssh HOST sudo -n runuser -l USER -c '...'`.
3. GitHub login: the script asks for the token (hidden).
4. Claude login: the script prints a link; open it, approve, paste the code.
5. `setup-worker-account --check USER`.
Steps 3 and 4 are skipped when already logged in; `--relogin` redoes both.

After adding a step to `setup-worker-account`, re-run it on the live workers (`tools/setup-worker-account USER` locally, `tools/login-remote-worker HOST USER` remotely). Workers set up earlier do not get new steps by themselves. The daily health check `worker-setup-drift` (#758) opens a card when one is behind.

## Who runs it
`claude` (it holds the ssh key; HOST is an alias in its `~/.ssh/config`), from a gsu plan, because it needs your terminal: [the plan](gsu-login-vps2-claude5.plan.md).

## Stop and resume a remote worker
1. Stop one worker: `tools/stop-all-claude --only NAME` (for example `--only claude5`), or the same from the app.
2. Resume: tap Resume in the app (the same as `--only NAME --resume`).
3. Check: the worker's `.status` file under STATE/STOP-ONE says "resumed".

Known gap (#630): stop on a remote worker does not save its work first. Uncommitted changes and unpushed commits on VPS2 stay there until the card runs again. Until #630 is fixed, let a remote card finish, or accept the loss.

## Secrets
Both tokens are typed or pasted at the remote terminal and handled by the two login scripts. The tool never reads, logs or stores them; they are not in argv, env or any file here. gsu-ask saves output only, never typed input.

## Not done here
- CLAUDE.md sync for remote workers (`sync-worker-rules` goes through this server's sudo).
- `board.env`: the router stays here (plan design 1), a remote worker has none.

## The exam is automatic (#756)
A new worker needs no manual exam. Once it is in the roster and idle with no row in the exam `results.tsv`, the router runs `tools/run-worker-exam` for it in the background (one exam at a time; the worker takes no card meanwhile). The heartbeat key `exam_running` names it. A fail queues one alert and is retried after 6 h. Until it passes, the worker gets no card with a hint word (#408). Turn off with `ROUTE_EXAM_AUTO=off`.
