# Lesson: an "After: PR N" hold needs a check that PR N does not wait on the card (#4900)
Topics: workers board-and-github

A dependency rule written as free text ("After: PR N") can form a cycle: the card waits on the PR, the PR waits on the card. Whenever a gate holds work on another item, ask what would make that item move, and whether it is this work. **Lesson:** test a hold with the cycle case and with a plain case that must still hold.
