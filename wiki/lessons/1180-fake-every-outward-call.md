# Lesson: a dry-run agent still needs one switch that gates every outward call (#1180)

The alarm agent has four ways out: card, comment, rerun, L4 item. One `filing()` check guards all of them, and the tests run both modes with fakes for gh, board, secretary and the model. Why: a dry run that only skips "the main thing" leaks side effects, such as a CI rerun.

Check: `bash modules/claude/alarm-agent/tests/test_run_alarm_agent.sh`; the dry-run test asserts no board and no secretary call.

Also: a dedup test that only reruns the script proves nothing (the inbox offset hides a broken dedup). Put the same key twice in one inbox. Mutation check found this.
