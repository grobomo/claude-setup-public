# Lesson: when a tracked thing gets a new kind, test the alarm for each kind (#4438)
Topics: comms-app testing

#4286 added request items beside question notes, but the pain job still read only questions, so old requests never alarmed. A shared helper (raise_overdue) is only useful when the job calls it. Gotcha: an early "no file, exit 0" also hid requests. Check: a fixture per kind, 61 min raises, 59 min does not.
