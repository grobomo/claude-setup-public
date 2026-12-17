# Lesson: re-read a file another process appends to right before you rewrite it (#989)

The CI trigger marks inbox entries triaged after a slow model run (minutes), while the watcher keeps appending to the same file. Rewriting from the snapshot taken at the start would drop every entry that arrived meanwhile. Fix: after the slow step, re-read the file, change only the entries you handled (matched by id), write atomically (temp file + rename), and keep lines you do not understand. Test it by appending from the fake runner.

Check: tests/test_trigger_role_agent.sh, case "append during run".

**Lesson:** never write back a stale snapshot of a shared file.
