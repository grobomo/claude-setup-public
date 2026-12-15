# Lesson: when the code rounds its input, a mutation smaller than the rounding step changes nothing (#513)

To prove the calendar screenshot check catches a broken view, I moved the 72h view's "< earlier" link 1 hour off. The check still passed. Not a weak test: the page rounds every `from=` down to its 3-hour slot, so a 1-hour shift lands on the same window. The mutation was "equivalent" (it does not change behaviour), so no test could catch it. Shifting by one whole slot (3 hours) made the round-trip check fail at once.

Rule: before blaming the test for a missed mutation, ask whether the mutant really behaves differently. Where input is rounded, clamped or normalised, mutate by at least one full step.

Check: the round-trip assertion lives in the CI screenshot run (no browser here); the mutation run is linked in PR for #513. To find it:

```
T=modules/comms-app/tests
grep -n 'earlier is not' $T/*.py
```
