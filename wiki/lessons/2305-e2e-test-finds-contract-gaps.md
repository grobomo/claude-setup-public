# Lesson: an end-to-end test through the real writer finds contract gaps that per-part tests miss (#2305)
Topics: testing shell-and-scripts

- Seen: each pain producer and sensor had its own passing test, but run through tools/fill-pain-inputs the idle-with-work producer always fails: the writer calls producers with no arguments, and this producer needs `STARTABLE_N WORKERS_FILE`.
- Why: unit tests call a part the way its author imagined, not the way the caller really does.
- Rule: for a producer -> writer -> consumer chain, add one test that runs the real writer on the real producers (stubs only at the edges: gh, tools/deadline), and run each consumer on healthy and failing data so it cannot pass by always saying 0 or always non-zero.
