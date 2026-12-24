# Lesson: warn well below a stop limit, because one tool result can add 20k+ tokens (#2784)
Topics: hooks

The #2760 live spike showed a single tool result can add 20k+ tokens, so a warning at 80k came after the 70k stop. The context hook now warns once at 55k. Adding a warn band also turns any older test that sits just under the limit into a warning case: pin such tests with CONTEXT_WARN.
