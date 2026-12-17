# Lesson: test "keeps the scroll place" from a middle position, never 0 (#1187)

A list rebuild (`textContent=""` then re-adding rows) resets scrollTop to 0. A test that scrolls to 0, refreshes and expects 0 passes with no keep-place code at all, so it proves nothing (PR 911 review, #1187).

- Pick a place the broken code cannot land on by accident (scrollTop=40, not 0 and not the end).
- Save the place before the clear, restore it after the rows are back.
- Check: remove the restore (tools/run-mutation) and the test must fail.
