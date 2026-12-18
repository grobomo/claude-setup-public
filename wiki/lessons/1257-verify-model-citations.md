# Lesson: trust a model's citation only if it names a source you gave it (#1257)

L2 now says "From the wiki: LINK" on answers. The model picks the page, but it can invent a plausible path. The code checks the path against the list of pages it put in the prompt and drops the stamp otherwise, so every stamped link exists and was really read. The same pattern fits any "cite your source" output: ask for an id from a closed list, then check membership in plain code.

Also: tests that add model runs in the middle of a test file can trip a daily-cap test further down (3 failures here). Put new runs at the end with a fresh log.

Check: `bash modules/l1-support/tests/test_triage_issue_with_l1.sh` (W3: a made-up path gets no stamp).

Topics: workers wiki-and-docs
