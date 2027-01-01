# Lesson: give the card filer a key option first, so later code can file by key (#4710)
Topics: board-and-github

A filer that must put an id in the title cannot rely on the caller typing it: #4693 was hand-filed without "dl-5cf21276:" and the ledger lost it. `tools/board add --key dl-KEY` now adds the prefix, refuses a title with a different key, and writes a hidden body marker so a later lookup finds the card in any state.

**Lesson:** build the small, testable primitive (the key option) before the reconciler that depends on it; each phase then ships as its own PR.
