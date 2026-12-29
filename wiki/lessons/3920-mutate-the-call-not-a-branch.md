# Lesson: to prove a test guards a transform, mutate the call site, not one branch inside it (#3920)
Topics: testing

A first mutation removed the escape from only the last text segment of `escape_mentions`; the test input had no mention there, so it printed NOT CAUGHT. Mutating `safe = escape_mentions(text)` to `safe = text` (the card's "drops the escape") was caught. Pick the mutant that matches the claim being tested.
