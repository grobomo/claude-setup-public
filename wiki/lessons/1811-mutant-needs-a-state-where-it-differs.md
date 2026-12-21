# Lesson: a mutation test bites only if the fixture has a state where the mutant acts differently (#1811)
Topics: testing security

The first "refusal never prunes" test had 8 copies, all inside the keep-8 window. A mutant that prunes before the checks deleted nothing there, so the test passed with the bug in. The fix was a fixture with 3 daily copies that expire at the refused send's clock (11 copies, keep set 8): now pruning early deletes 3 files and the test fails. Before writing a mutation test, ask "in this fixture, what would the bug actually do?" If the answer is "nothing", change the fixture.

Second point, for forced-command receivers: read tar members as bytes into a temp file you name yourself, never `tarfile.extract`. Then member names, links and `../` paths cannot write anywhere, and a whitelist regex on the bare name is the whole path policy.
