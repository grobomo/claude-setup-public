# Lesson: when two launchers must do the same run-start steps, make both call one script; and count inodes, not only bytes (#4090)
Topics: workers deploy-and-services

Remote runs start through worker-launch, whose head is only `cd`; local runs start through route-start, which runs six run-start steps (park, heal-user-manager, user units, clean-own-tmp, scratch-gzip, silent-watch). Each step was added to route-start only, so the remote host never cleaned its worktrees and ran out of inodes at 63% bytes (RCA 0044). Lesson 4011 hit the same gap for `--effort` and fixed only that setting.

- When a local-vs-remote gap shows up a second time, fix the design: one shared script both launchers run, plus a test that fails when a step lives in only one of them.
- A disk check on blocks says nothing about inodes; an ext4 inode count is fixed at mkfs. Check both (`df -i`, statvfs `f_ffree`/`f_files`).

Check: `grep -n '^HEAD = ' modules/remote-workers/worker-launch` shows whether the remote head runs the shared prep script.
