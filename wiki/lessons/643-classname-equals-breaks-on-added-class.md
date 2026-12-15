# Lesson: test a DOM class with classList.contains, never className == (#643)

The Now header showed "Now (10)" with 5 workers. filter() counted every child of the Now list except those whose `className` was exactly `"grp"` (header) or `"cb"` (status block). The reload animation, drop(), adds the class `drop` to every visible element, status blocks included, and never takes it off until the next reload. From then on a block's className is `"cb drop"`, the exact test misses it, and each block counts as a card: 5 cards + 5 blocks = 10. It was intermittent because it needs a reload animation and then a later filter() run (a list refresh, a search, the unread switch).

Rule: `el.className == "x"` breaks the day any other code adds a class. Use `el.classList.contains("x")` (MDN: https://developer.mozilla.org/en-US/docs/Web/API/Element/classList). Better still, count what you want positively (here: `li` rows that are not the header) instead of "everything minus known skips": a new kind of child then stays out of the count by default.

Check: `grep -n 'className==' modules/comms-app/serve-comms-app.py` shows no exact class test in filter() or drop() (one remains in the link menu, line ~4299, left alone: nothing adds classes there); the browser check "#643" in take-screenshots.py loads 5 blocks + 5 Now cards, waits out the drop, re-runs filter() and expects "Now (5)".
