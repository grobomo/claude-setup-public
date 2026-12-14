# Lesson: a "save the old value, then overwrite" action must not save again when repeated (#383)

`POST /api/p0` stores a card's old priority, then sets it to P0, so the card can get its old priority back later. A second tap on the same card would read the priority again, find "P0" (set by the first tap), and store P0 as the "old" value: the original priority is lost for good. The fix is to check the stored record first: same card again = no change at all. The same trap exists in any undo/restore design (saved settings, a "previous column" for a board card): repeat the action twice in a test and check the saved value is still the first one.

Check: a test that runs the action twice and asserts the stored "old" value did not change (comms-app test AH6).
