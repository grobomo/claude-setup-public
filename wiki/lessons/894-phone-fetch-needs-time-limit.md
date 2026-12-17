# Lesson: every phone-facing fetch needs a time limit and an error text (#894)

The new issue form said "creating..." forever: the server was swapping, gh calls took 40-86 s, and the browser fetch has no timeout of its own. Nothing was shown, nothing was created.

Rule: a button that writes (fetch POST) goes through `tfetch` (help.js): AbortController after NEW_TIMEOUT_MS, and a visible text on timeout. Keep the user's typed input until success. The server side needs a total budget smaller than the client limit (`NEW_BUDGET_S` < 90 s), or it keeps working after the client gave up. A per-call timeout is not enough when a handler makes several calls in a row.

Check: `python3 -I modules/comms-app/tests/test_new_issue_timeout.py` (fake gh that sleeps; static check that no bare fetch of api/new or api/upload is left).
