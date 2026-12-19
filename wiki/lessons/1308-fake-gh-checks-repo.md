# Lesson: a fake gh must check the -R repo, or a wrong-repo bug passes every test (#1308)

Topics: testing board-and-github

tools/write-qa-notes searched PRs in the board repo. Its fake gh answered `pr list` for any repo, so the tests stayed green while every live note said "no merged PR found". Fix: the fake answers `pr list` only for the code repo, and a test asserts the board repo never gets `pr list`.

Reuse: when a tool talks to more than one repo, make each fake answer only for the repo it should be asked.
