# Lesson: when one flex child shrinks, cap the others by a total budget and test the worst case (#4860)
Topics: comms-app testing

Caps like `max-height:30vh` on three fixed siblings add up to more than the screen; the one shrinking child (the card text) ends at 0 px. Give the flexible child a minimum (here 8 lines) and test it with the longest title, the most buttons and the smallest phone (375x667). **Lesson:** check the sum of caps, not each cap. Gotcha: `-webkit-line-clamp` needs `display:-webkit-box`, `-webkit-box-orient:vertical` and `overflow:hidden` together (MDN).
