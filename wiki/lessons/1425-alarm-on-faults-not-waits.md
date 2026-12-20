# Lesson: alarm on a fault, never on a wait that is the design (#1425)
Topics: workers testing

An approved PR ages in a one-at-a-time merge queue by design, so an age threshold on it fires forever (97% of alarm events). Define the fault first: here an unreviewed old PR, or a queue head that is approved, CI green and has seen no merge for N min. **Lesson:** test with a fixture of the real shape (5 approved PRs, hours old, a recent merge) and expect zero alarms. Gotcha: measure a stall from the last merge too, or the next head alarms the moment the previous one merges.
