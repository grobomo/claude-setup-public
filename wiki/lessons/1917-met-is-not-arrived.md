# Lesson: one event type can mean two things; tell them apart from data you already write (#1917)
Topics: workers testing

`deadline.fired` came from both "time arrived" and "marked done". Instead of a new hub state, a journal entry written before the fire marks "met". Order matters: write the marker first, or the consumer can see the event without it.

Check: tests/test_bell_met_deadline.sh.
