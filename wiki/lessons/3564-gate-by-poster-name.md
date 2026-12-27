# Lesson: a gate rule for "the manager" needs a poster name that tells the voices apart (#3564)
Topics: board-and-github testing
<!-- Index: Lesson 3564: poster names for gate rules || a named --as voice must not look like the manager -->

gate_poster() mapped every non-router voice to plain "secretary say", so a rule for the manager would also have hit planner posts. Now a named --as voice is "secretary say --as NAME". Check: tests/test_claim_gate_eta.sh (planner voice passes). Mutation: emptying the ETA pattern fails the ETA cases.
