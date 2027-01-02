# Lesson: a job that posts through a gate needs a test that runs the gate, and a failing post must raise pain (#4664)
Topics: workers testing

The P0 log job was refused on every run for days: its test stubbed the poster, and a refusal only wrote the journal. Feed the real body to the real check (claim_gate.check), prove the old body fails, and count refusals in a row so the Nth raises a signal. See wiki/rca/p0-log-post-refused-by-evidence-gate.md.
