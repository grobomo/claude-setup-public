# Log in a remote worker (VPS2 steps 4-5, #468)

`tools/login-remote-worker HOST USER` sets up and logs in one worker account on a remote host, for example `vps2 claude5`. Plan: [vps2-workers.md](../plans/vps2-workers.md) steps 4-5.

## What it does
1. Checks the host answers, the user exists, both root-owned login scripts are installed (role `vps_remote_workers`) and `claude` is on the worker's PATH.
2. Runs `tools/setup-worker-account USER` on the host: gh binary (sha256 checked), status hook, clone, git identity. Each command goes `ssh HOST sudo -n runuser -l USER -c '...'`.
3. GitHub login: the script asks for the token (hidden).
4. Claude login: the script prints a link; open it, approve, paste the code.
5. `setup-worker-account --check USER`.
Steps 3 and 4 are skipped when already logged in; `--relogin` redoes both.

## Who runs it
`claude` (it holds the ssh key; HOST is an alias in its `~/.ssh/config`), from a gsu plan, because it needs your terminal: [the plan](gsu-login-vps2-claude5.plan.md).

## Secrets
Both tokens are typed or pasted at the remote terminal and handled by the two login scripts. The tool never reads, logs or stores them; they are not in argv, env or any file here. gsu-ask saves output only, never typed input.

## Not done here
- CLAUDE.md sync for remote workers (`sync-worker-rules` goes through this server's sudo).
- `board.env`: the router stays here (plan design 1), a remote worker has none.
