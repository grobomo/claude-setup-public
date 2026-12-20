# Lesson: a flex item with text wraps to its shortest word when the row is tight, so set white-space:nowrap on a title that must stay on one line (#1012)
<!-- Index: Lesson 1012: nowrap keeps a flex title on one line -->

At 375 px the todo title was a flex item next to a flex:1 icon group. Flex lets a text item shrink to its longest word, so "Claude todo" broke into two lines. `white-space:nowrap` makes its minimum width the whole text, so the icons give way instead. The browser check was skipped here (RAM), so the real 375 px measure runs in CI.
