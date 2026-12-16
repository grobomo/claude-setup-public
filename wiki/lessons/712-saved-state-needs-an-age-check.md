# Lesson: state saved before a session reset needs an age check (#712)

The app showed a task line from hours earlier. The secretary saves the current line in a resume file and puts it back after each item; the saved line was set before a context reset and never replaced, so every item restored it. The line writer made it worse: it refused PR numbers ("not Now or Queued; kept") and so kept the old line all session.

Rule: anything saved "to restore later" carries a time, and the restore ignores it when too old (here 2 h, then the standing duty line #700). A guard that only refuses bad input ("kept") must also say what to show instead.

Check: `sh modules/claude/continuous-work/tests/test_record_claude_status.sh` (stale resume -> #700, fresh kept) and `bash modules/claude/continuous-work/tests/test_task_line_now_626.sh` (R6: a PR maps to #700).
