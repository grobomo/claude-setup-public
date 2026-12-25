# Lesson: a test of code that reads a cutover switch must point CUTOVER_STATE at a temp dir (#3028)
Topics: testing board-and-github
<!-- Index: Lesson 3028: tests set CUTOVER_STATE when code reads a switch || follower, shim -->

Code that calls `cutover.is_new` reads the live state dir when `CUTOVER_STATE` is unset, so a unit test passes or fails by whatever the host switch says. Set `CUTOVER_STATE` to a temp dir at the top of the test (absent file = old) and write the word file for the `new` case. Mutation (drop the switch check) is caught by both the unit test and scenario `follower-shim-loop`.
