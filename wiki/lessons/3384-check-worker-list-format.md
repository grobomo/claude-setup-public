# Lesson: ROUTE_WORKERS is space-separated; a comma list is one worker named "a,b" (#3384)
Topics: workers testing

A router test with ROUTE_WORKERS=claude2,claude3 ran, but every check saw one worker "claude2,claude3", so per-worker rules (exam pass, pins) never matched. A debug print of the arguments in a throwaway copy showed it in one run. Rule: copy the worker list format from an existing test, and print the real arguments before blaming the logic.
