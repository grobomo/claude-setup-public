# Lesson: to cap a list at N rows at every text size, fix the row height in em and set max-height to N times it (#1119)

- A max-height in px breaks when the user changes the text size; in em it scales with the font of the same element.
- Rows must stay one line (`white-space:nowrap`, ellipsis), or a wrapped row eats two slots and the "N rows" promise fails.
- Keep a list pinned to its newest (bottom) row with `scrollTop=scrollHeight` after each fill, but remember when the user scrolled up and stop then. A box that is `display:none` has no height, so also re-pin when it opens (a ResizeObserver does it without hooking every toggle).
- `flex-direction:column-reverse` also pins to the bottom with no JS, but then the DOM order (what screen readers read) is the reverse of what is shown; avoided here.

Check: modules/comms-app/tests/test_sched_box_scroll.py (text) and sched_box_scroll in take-screenshots.py (browser: 20 runs, 8 rows shown).
