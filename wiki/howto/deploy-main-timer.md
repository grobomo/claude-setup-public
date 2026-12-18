# Deploy main to the live tree (timer)
<!-- Index: Deploy main to the live tree || tools/deploy-main: pull, health check, roll back (#289) -->

`tools/deploy-main` (#289, plan [workers-do-all-work.md](../plans/workers-do-all-work.md) step 4c, decision [0052](../decisions/0052-workers-have-full-control.md)). Runs as the claude user, never root. The live tree must be a git clone first ([swap guide](swap-live-tree-to-git-clone.md)).

Each run: fetch main; nothing new -> exit silently. Local edits or a non-fast-forward -> alarm, no deploy. Otherwise `git merge --ff-only`, copy changed user units that are already installed and `daemon-reload`, then health checks: syntax of each changed script (`bash -n` for `.sh`, compile check for `.py`, and for files with no extension the first line decides: a bash/sh or python shebang picks the checker; no shebang = skipped). Then running user services that use a changed file are restarted (#345): a running `.service` (not oneshot, not deploy-main itself) whose `ExecStart` or `WorkingDirectory` is in the live tree and whose directory holds a changed file, or whose own unit file changed. Each must be `is-active` afterwards, then `HEALTH_CMD` runs if set. Any failure: `git reset --hard` to the old commit, old units put back, the same services restarted again, alarm, and that commit is not tried again (a newer one is).

Root-installed paths (sudo-window, hardening, system, network, claude-user, vps-builder, anything named sudoers) are never installed by this tool. A change to one opens a card "Needs gsu plan: SHA" (via `CARD_REPO`, or `CARD_CMD` in tests); the files still arrive in the git tree. One card per root file SET: the hash of the sorted list is kept in `deploy-carded-sets.txt`, so a rejected commit followed by a newer one touching the same root files opens no second card.

Alarm = a line in `~/.local/state/claude-setup/deploy-alarm.txt` plus `ALARM_CMD` if set. Log: `deploy-main.log` in the same folder. Wiring the alarm file into `tools/worker-alarm` is a follow-up.

Install by hand (user units, no sudo): copy `modules/claude/continuous-work/deploy-main.{service,timer}` to `~/.config/systemd/user/`, then `systemctl --user enable --now deploy-main.timer`. Test: `bash tests/test_deploy_main.sh` (offline, 33 checks). CI wiring (.github/workflows/test-modules.yml) is a follow-up: the worker token has no workflow scope.
