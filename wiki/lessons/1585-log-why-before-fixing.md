# Lesson: log the reason of a refusal before hunting its cause (#1585)
Topics: workers shell-and-scripts

19 "refused (rc 1)" lines said nothing about why: the sweep threw away the hand-merge message. hand-merge-pr has about 10 gates that exit 1, so the cause could not be guessed. The first fix is the log line (`: reason`), the second is the cause, once the next refusal names itself.

**Lesson:** a fallback path that logs only an exit code hides its own cause. Log the last stderr line next to the rc.
