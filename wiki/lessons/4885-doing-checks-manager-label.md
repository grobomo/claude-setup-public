# Lesson: a new guard in a shared script breaks every test fake that answered "no labels" (#4885)
Topics: board-and-github testing
<!-- Index: Lesson 4885: doing refuses unlabelled cards || fix fake gh in sibling tests -->
- A guard that reads labels makes an empty fake `gh` mean "no manager label". Three older doing tests failed; their fakes now print label:manager.
- Run every test of the script you change, not only the new one.
