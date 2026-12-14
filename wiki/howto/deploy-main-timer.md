# Deploy main to the live tree (timer)

`tools/deploy-main` (#289, plan [workers-do-all-work.md](../plans/workers-do-all-work.md) step 4c, decision [0052](../decisions/0052-workers-have-full-control.md)). Runs as the claude user, never root. The live tree must be a git clone first ([swap guide](swap-live-tree-to-git-clone.md)).

Each run: fetch main; nothing new -> exit silently. Local edits or a non-fast-forward -> alarm, no deploy. Otherwise `git merge --ff-only`, copy changed user units that are already installed and `daemon-reload`, then health checks (`bash -n` on changed `.sh`, compile check on `.py`, then `HEALTH_CMD` if set). Any failure: `git reset --hard` to the old commit, old units put back, alarm, and that commit is not tried again (a newer one is).

Root-installed paths (sudo-window, hardening, system, network, claude-user, vps-builder, anything named sudoers) are never installed by this tool. A change to one opens a card "Needs gsu plan: SHA" (via `CARD_REPO`, or `CARD_CMD` in tests); the files still arrive in the git tree.

Alarm = a line in `~/.local/state/claude-setup/deploy-alarm.txt` plus `ALARM_CMD` if set. Log: `deploy-main.log` in the same folder. Wiring the alarm file into `tools/worker-alarm` is a follow-up.

Install by hand (user units, no sudo): copy `modules/claude/continuous-work/deploy-main.{service,timer}` to `~/.config/systemd/user/`, then `systemctl --user enable --now deploy-main.timer`. Test: `bash tests/test_deploy_main.sh` (offline, 18 checks). CI wiring (.github/workflows/test-modules.yml) is a follow-up: the worker token has no workflow scope.
