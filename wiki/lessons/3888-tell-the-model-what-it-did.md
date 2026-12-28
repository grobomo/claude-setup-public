# Lesson: give the model the state of what it already did, read from the real store, or it answers from memory (#3888)
Topics: comms-app testing
<!-- Index: Lesson: show routed requests and their state (#3888) -->

The receptionist could not say what became of a request it passed on: recent.md had the chat turns but not the queued items. Fix: list each request routed from that chat with its state, read from the secretary DB read-only at prompt time (waiting, answered on #N, card #N filed, closed: note). Rule: when a model must report on its own past actions, write their current state into its context from the source of truth; do not expect it to infer it from the chat log.

Check: modules/comms-app/tests/test_route_new_title.py writes each state into a fake secretary.db and reads recent.md.
