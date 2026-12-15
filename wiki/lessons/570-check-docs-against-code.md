# Lesson: before copying a doc's claim into a new doc, check it against the code (#570)

Writing wiki/howto/run-a-p0.md, I was about to repeat use-p0-all-hands.md: "End P0: the card goes to Verify with Priority P1". Reading `p0_end()` in modules/comms-app/serve-comms-app.py showed it only sets P1 and removes STATE/P0; nothing moves the card. The old page had been wrong since #381, and the manager guide relied on it.

Rule: a new doc that restates behaviour cites the function, and each claim is checked there, not in the older doc. Fix the older doc in the same change.

Check: `grep -n "def p0_end" -A20 modules/comms-app/serve-comms-app.py` shows no board move.
