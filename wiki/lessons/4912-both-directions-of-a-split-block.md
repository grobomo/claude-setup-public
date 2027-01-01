# Lesson: test a per-resource block in both directions, core spent and graphql spent (#4912)
Topics: board-and-github testing
<!-- Index: Lesson 4912: test a per-resource block both ways || gh shim and run() -->

The per-resource primary block (#3560) had tests for "core spent, graphql free" in the shim, but "graphql spent, core free" only in run() (GL33, GL42). Card #4912 asked whether the other path still blocked both. It did not; the gap was a missing shim test (S33-S35). Rule: when a block is split by key, test each key spent alone, in every entry point (run() and the shim). A mutation that reads one block file for all resources fails both test files.
