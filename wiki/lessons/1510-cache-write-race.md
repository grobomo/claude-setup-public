# Lesson: a shared cache marked stale by a writer must also be saved stale by a reader that started before the write (#1510)
Topics: board-and-github testing

- What: `tools/board` marks its shared cards copy stale after a write (mtime 0, #669, #1186). A read that began before `board add` saved its copy after the mark, with a fresh mtime. The next reads, like the router's, trusted that copy for a whole TTL, and the new card was missing from it.
- Fix: the write also touches a stamp file. A read notes when it started. If the stamp is newer at save time, it saves the copy as stale.
- Test it: make the stub gh run the write in the middle of the read (`tests/test_board_add_race.sh`). Two separate commands in order never hit the race.
- Gotcha: no slack on the time compare. A 1 s margin also marked reads that started just after a write, and broke 4 copy-kept-fresh tests.
- Gotcha: in a PR body, raw `PASS  R0` lines read as a "passed 0" claim to grade-worker-pr counts; write the result as `FILE: N checks`.
