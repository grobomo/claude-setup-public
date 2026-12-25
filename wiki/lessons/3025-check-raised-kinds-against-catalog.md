# Lesson: a name one file emits and another file looks up needs a test that reads both files (#3025)
Topics: testing

The hook raised `tool_failure_repeat`, the catalog lacked it, and every test passed: each side was tested alone. The responder quietly routed the case to the manager as "unknown". tests/pain/test_raised_kinds_in_catalog.py now greps every literal `--kind` and checks it against modules/pain/catalog.json. Gotchas: skip comment lines (a comment "reads --kind and --source" matched as kind "and"), and list each non-literal (variable) kind as a named skip so a new one cannot slip past unseen.
