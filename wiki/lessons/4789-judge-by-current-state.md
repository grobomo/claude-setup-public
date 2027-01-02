# Lesson: judge CI by the state at the head, and check main first (#4789)
Topics: workers testing

A stale claim ("X failed at an old commit") is fixed by showing the model the state at the head, not by erasing findings in code. Before adding a retry path for "not yet", look on main: #4798 had already landed one, and a second contract doubled the router work.
