# Lesson: when a parser checks two title forms, test a title that has both (#1760)
Topics: workers testing

The merge sweep checked "#M lead" and "(part of #N)" separately and let "part of" win, so every sub-card PR ("#M ... (part of #N)", #655) verified nothing and P0 mode stalled (#1728). The docstring and tests named each form alone; none named the combination, which was the common case. Rule: list the combinations of the forms you parse, and give each a test (here: M != N, M == N, no lead).
