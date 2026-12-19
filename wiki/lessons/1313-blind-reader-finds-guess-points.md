# Lesson: a fresh subagent given only the doc finds the guesses its author cannot see (#1313)

Topics: wiki-and-docs testing

The author of a how-to knows what each step means, so they cannot see where a beginner must guess. For #1313 a fresh subagent read only the customer quickstart and played a non-technical phone user. Round 1 listed 36 guess points (how to paste, what the prompt is, what `less` does, what to do when a key exists); round 2, after fixes, 17, mostly smaller. One was a real design gap no lint could find: step 10 asks Claude to follow a guide the fresh VPS does not have.

How to apply:
- Prompt: "read ONLY this file, list every point where you would have to guess". Forbid other files, or it fills gaps from the repo.
- Run it again after each fix round; stop when what is left is design work, and list that in the PR.
- Pair it with a test for what can be checked by script (step fields, 38 columns, no placeholders): the subagent finds new gaps, the test keeps old fixes from coming back.
