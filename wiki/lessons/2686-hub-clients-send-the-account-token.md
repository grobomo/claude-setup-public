# Lesson: a hub client must send the account token, never a fixed name (#2686)
Topics: hub testing

The stub hub accepts any token, so a client with a literal token (import-board, ingest) passed every test and got HTTP 401 on the real hub. **Lesson:** test clients against a hub (or proxy) that accepts only the account token (tests/ingest/test_account_token.py), and keep a repo test that scans modules/ for literals (tests/test_no_literal_hub_token.py). A stub that is more lenient than production hides this class of bug.
