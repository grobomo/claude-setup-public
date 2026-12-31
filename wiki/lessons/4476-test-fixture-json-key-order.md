# Lesson: a test that looks for a JSON row by its text must dump it the same way the fixture wrote it (#4476)
Topics: workers testing

The planner test helper set_feed writes rows with `json.dumps(r, sort_keys=True)`. A check `assertIn(json.dumps(row), feed)` then fails on a row that is really there, because the key order differs. Compare with the same `sort_keys=True`, or parse the lines back and compare dicts. Seen while testing the delegate-row cut in modules/runner/start-planner-run (#4476).
