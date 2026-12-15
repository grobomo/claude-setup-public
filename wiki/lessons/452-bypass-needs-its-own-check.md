# Lesson: a bypass of a safety check must still check that it has something to bypass (#452)

`secretary say` refuses a comment that would hide the user's open question (#177). `--withdraw` (#291) skips that check entirely. For `--decided` (#452, the manager decides for the user) skipping was not enough: if the user answered a minute ago, a skip-the-check flag would post "Decision (manager's call)" over the user's own answer. So the open-ask test was split out of the refusal into one lookup, `asked()`, and both paths use it: plain say refuses when an ask is open, `--decided` refuses when none is.

Pattern: when you add an override to a guard, turn the guard's condition into a function and make the override require the opposite condition, instead of just skipping the guard. The override then cannot fire in a state it was not meant for (a race, a stale view).

Check: a test where the state already changed (the user answered) and the override is refused (tests/test_secretary_say.sh D5, D6). Mutation: make the lookup always find an ask; D5 and D6 fail.
