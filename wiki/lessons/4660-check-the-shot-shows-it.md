# Lesson: a screenshot step must check its subject is on screen, not only in the page (#4660)
Topics: testing

The #4540 step asserted the worker block was in the DOM, then took `3-thread-worker-block`. The CI artifact of PR 4148 (run 53022041248) showed the thread scrolled to the newest comment: the block, at the top of the scroll box, was not in the picture. A DOM check passes for an element scrolled out of view.

Pattern: before `snap(name)`, scroll the subject in and compare its bounding box with the scroll container's box; fail if it is outside. Then the picture is proof, not decoration.

Gotcha: the phone width in `take-screenshots.py` is `PHONE_W = 375`, not 390; read the constant before asking for a width.
