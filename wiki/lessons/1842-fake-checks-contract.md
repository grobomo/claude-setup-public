# Lesson: a fake server in a test should check its canned answer against the contract, so the fake cannot drift from the real API (#1842)
Topics: testing

The status page test (#1842) answers GET /status from a fake Unix-socket hub. Its seed is checked against `types.Status` in modules/hub/contract/hub-api.json (every key known, every required key present), so a contract change breaks the test instead of leaving a fake that passes against an API that no longer exists.
