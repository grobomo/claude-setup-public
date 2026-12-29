# Lesson: classify noise at intake, so no manager turn is spent on it (#3940)
Topics: board-and-github testing

A pure worker status note (no question, FLAG, ask marker or send-back, and not the user) is closed in `tools/secretary collect` and listed by `secretary status-digest`. Gotcha: the card assumed these reached the manager, but collect already skips non-owner comments; read the intake path before designing the filter. A test with all four fixtures plus a mutation that drops the question check proves each guard.
