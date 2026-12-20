# Lesson: a memory-kill investigation needs three logs: where RAM is, who killed, how the victim ended (#1614)
Topics: deploy-and-services shell-and-scripts

On 2026-12-19 three fresh manager Claudes lived 3-15 s and died, and nothing named the cause: the sampler showed per-process RSS (no process over 53 MB) while the user cgroup held 1.5-2.2 GB (page cache, shmem, kernel memory, not processes), earlyoom's kill lines sat in a journal the manager cannot read, and claude-work.log only said "ended at once". Fix: log `memory.stat` anon/file/shmem/kernel per slice plus oom_score per top process, read earlyoom's lines through group systemd-journal, and log exit status plus the last pane lines when Claude dies within 60 s.

Two traps found while testing: tmux needs `remain-on-exit` set in the same call as `new-session` (a Claude that dies in the first second otherwise leaves no pane to read), and a dead pane's own output sits in the scrollback, so `capture-pane` needs `-S -30`. Also `journalctl` exits non-zero with its "not seeing messages" hint, so `|| out=` hid the permission problem as "no kills".

Check: `bash tests/test_start_claude_work.sh` (8b-8d), `tests/test_log_memory_hogs.sh`, `tests/test_read_earlyoom_kills.sh`.
