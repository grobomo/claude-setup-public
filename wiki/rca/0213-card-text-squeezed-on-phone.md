# RCA: card text squeezed to zero lines on a phone (#4860)
<!-- Index: RCA: card details text area squeezed by title, buttons, send box || fixed in #4860, part of #1728 -->

Found: planner draft dl-8ea8b2c8. User quote (#4351): "Sometimes when title is long or buttons are present, text gets lost."

## Symptom
Measured in the browser image, 375x667, longest title plus 4 answer buttons: the card text area (#scr) was 0 px tall (0 lines). At 390x844 it was 7.4 lines with a short title. Before the fix with a one-line title at 375x667: 2.2 lines.

## 5 whys
1. Text area 0 px: it is the only flex child that shrinks (`min-height:0`, #3993); head, answers and send box are `flex-shrink:0`.
2. Those three had generous caps: title 30vh, answers 30vh, send box 45vh. Sum 105vh, more than the screen, so the text got what was left: nothing.
3. Each cap was set alone, for its own reason (#3993 pinned the bars so the scroll bar would not run beside buttons).
4. Nobody owned a budget for the text area.
5. No layout test measured the text area with a worst-case card; #3993's test only checks that the bars do not scroll.

## Why the system let it happen
Caps were checked one at a time. A test with the worst case (long title, many buttons, smallest phone) would have shown 0 lines.

## Fix
See ux-principles "Card text keeps room". Test: test_details_text_room.py.

## System that prevents it
Enforced by: modules/comms-app/tests/test_details_text_room.py (worst-case card at 375x667 must show 8 lines; runs in the browser check)
Proof signal: card details text lines at 375x667, longest title: 8 or more
Check: manual no command measures this signal yet, a person reads it
