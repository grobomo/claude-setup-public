# Lesson: a stub that logs argv must flatten newlines, or line counts lie (#1335)
Topics: testing
<!-- Index: Lesson: flatten stub argv logs (#1335) || one line per call -->

A stub `claude` that did `echo "$*" >> log` wrote one line per newline in the multi-line prompt, so "number of calls = wc -l" was wrong and 9 of 12 checks failed with no clear cause. Pipe the args through `tr '\n' ' '` and end each call with one newline. Debug tip: when every check fails the same way, print what the helper (`calls`) returns before blaming the code.
