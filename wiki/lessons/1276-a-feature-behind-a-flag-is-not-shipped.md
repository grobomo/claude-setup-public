# Lesson: a feature built behind an off-by-default flag is not shipped until the flag is flipped (#1276)
Topics: comms-app testing

The chat web turn (#1124, #1262) was built and tested, but only ran with `WEB_TURN=1`, which nobody set. A user pasted a link and got a normal tool-less answer with no page read. Each phase card closed as "built" while the user-visible goal was still off.

Check: the last phase of a flagged feature flips the default (here `WEB_TURN=0` is the off switch) and the test runs with the flag unset. Also turn every failure into a visible line ("could not read that link: WHY"), never a silent fallback.
