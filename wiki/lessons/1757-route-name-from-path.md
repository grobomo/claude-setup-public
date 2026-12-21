# Lesson: a handler name built from a URL path loses leading underscores, so fail at startup for a missing handler (#1757)
Topics: testing

I derived handler names from contract paths with `re.sub(r"\W+","_",path).strip("_")`. `/_test/reset` became `test_reset`, not `_test_reset`, and every call returned 500 instead of an error at startup. Fix: one `handler_name()` function, and the server refuses to start if a contract route has no handler. **Lesson:** when a server is driven by a data file, check at startup that every entry has code; and a test that asserts every contract route was called catches the reverse gap.
