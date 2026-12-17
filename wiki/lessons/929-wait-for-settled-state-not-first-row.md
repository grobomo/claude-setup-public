# Lesson: a UI check must wait for the state it judges, not just the first row (#929)

block-has-card failed for every worker at once. The app only moves a block under its Now card after both /api/status and /api/list arrived (attach() in serve-comms-app.py), so a snapshot taken after the first board row but before the second fetch sees blocks with no card. #919 waited for the first row only.

- Wait with the check's own JS (`page.wait_for_function`) up to a short limit. A real fault still fails after the limit: waiting must never hide it.
- Test both sides: card arrives late -> pass; card never arrives -> still fails.
- Check: `python3 -I modules/comms-app/tests/test_snap_live_app.py`; remove the `wait_for_blocks(page)` call and T10c fails.
