# Lesson: an approval file must be newer than the objection it clears, not just name the same head (#2583)
Topics: workers testing
<!-- Index: Lesson: OK must postdate the send-back (#2583) -->

PR 2270 merged after a send-back because the router checked only that an .ok existed for the head; the auto-review had written it 2 s before the send-back. Keyed state (same head) is not enough when two actors write about the same key: compare times. Test it with `touch -d` on both sides of the event time.
