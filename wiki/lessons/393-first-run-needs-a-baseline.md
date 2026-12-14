# Lesson: a "show what is new" feature needs a baseline for its first run (#393)

#352 showed only flags newer than a mark file. With no mark file the code fell back to the last 24 hours, so the first run after deploy replayed 65 old, already handled flags. Fix: with no mark, look back one hour only. Any "new since last time" logic must decide what "last time" means when there is none.

Also: tests of the Stop hook fail 46 of 136 checks inside a `claude -p` worker, because the hook skips headless sessions (#84). Run them detached (`setsid -f bash tests/test_work_hooks.sh > out`) so the parent chain has no claude.

Check: no mark file plus only old flags gives no block (test 22a); with the old 24 h window, 22a fails.
