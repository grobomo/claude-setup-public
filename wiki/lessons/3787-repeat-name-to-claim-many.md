# Lesson: to claim N items from a one-per-name picker, pass the name N times instead of adding a new mode (#3787)
Topics: testing

`p0_step.py pick` pairs workers with free keys by `zip`. Naming the same worker three times gives three keys and three claim rows under the same lock, so route-start needed no picker change. Gotcha: when the default changes (one key -> up to 3), old tests that assumed one key per run must pin the old input (MAX 1) instead of being rewritten.
