# Lesson: substring tests on CSS miss syntax errors (#731)

#724 shipped `color:var(--bubble)min-width:44px` (a missing ";"). The text test passed because it only checks that substrings are present. The browser drops the whole declaration, so only the CI browser run caught it.

Rule: a test that matches CSS text proves the text is there, not that it parses. Add a cheap structural check (split into rules and declarations) next to the substring tests. `modules/comms-app/tests/test_css_lint.py` does this: no ":" in a declaration, or a second `name:` inside a value, fails.

Check: put the typo back (`tools/run-mutation`); the lint prints `FAIL ... missing ';'`.
