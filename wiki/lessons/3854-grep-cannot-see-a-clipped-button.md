# Lesson: a grep step cannot test an app screen; tap it in a browser (#3854)
Topics: comms-app testing

A card on an app screen passed Verify with a `grep -q TEXT FILE` step: the text was in the source, the button was clipped in the header and a finger could not hit it. A browser check at phone size (390x844) with `document.elementFromPoint` at the control's center sees what the user sees. Use `tools/run-app-flow`; `board verify` refuses a grep-only app-screen card.

**Lesson:** test a tap with elementFromPoint at the center, not with the source text.
