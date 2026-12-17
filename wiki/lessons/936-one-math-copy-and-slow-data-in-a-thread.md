# Lesson: a slow report feeds a page through a cache and a thread (#936)

**Lesson:** to show a CLI report in the app, split the tool into `flow_data()` (numbers) and printing, add `--json`, and have the app import that function: one copy of the math. The data read is slow (GitHub), so the page never waits: it returns the cached numbers and starts one background refresh when older than the TTL. On failure keep the old numbers and retry soon (not after a full TTL), and catch `BaseException` because the tool calls `sys.exit(3)` on a gh error. **Gotcha:** a test that renders the page also triggers a refresh thread; set the cache fresh first or the thread races the test. Source: #936, #913.
Check: run tests/test_report_card_flow.sh and modules/comms-app/tests/test_flow_panel.py.
