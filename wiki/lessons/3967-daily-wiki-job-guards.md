# Lesson: a no-merge guard needs its own test, not just a later "no diff" check (#3967)
Topics: testing wiki-and-docs
The daily wiki job has two guards: skip when no PR merged, and skip the PR when the claude run changed nothing. The second hides a missing first (the run just reverts and finds no diff), so a mutation of the first passed until the fake claude recorded that it was started. Test "the expensive step did not start", not only "no PR came out". Also keep the model's edits to a listed set of pages by reverting every other changed file in code, not by trusting the prompt.
