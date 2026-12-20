# Lesson: to pick the latest of many hash-named files, sort by mtime, not by name (#1526)
Topics: testing

A test meant to prove an ordering fix must put the expected winner where the old order puts it last. My first O17 used a sha that sorted first, so the mutation passed unnoticed (NOT CAUGHT); run the mutation before trusting the test.
