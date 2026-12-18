# Lesson: a card that says "keep the switches" may name switches no code has (#1315)

Topics: workers testing

The card asked to keep UX_WALKER_ENABLED and UX_MAX_CARDS "on the new path", but grep showed they existed only in the plan. Grep for each named thing before trusting the card; build what is missing and say so in the PR.

A fake chain (env-selected stand-in programs for each step) tests wiring without a browser or a model.
Check: grep -rn NAME .
