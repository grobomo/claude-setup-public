# Lesson: a test fixture must have the live data's shape, or the check never runs live (#4031)
Topics: workers testing

FD-body (#3847) read a card's `body` from the cards-json shared copy. The tests used cards with a body, so they passed. Live, that copy has no bodies (2693 cards, 0 with a body), so the check never matched and the feed raised false feed-dropped rows (5 on 2026-12-28, part of #1728). Fix: read the Why line per card (cached, newest first, time-boxed), and accept both Why forms ("planner draft KEY", "planner draft STEP N (KEY)").

Check: when a rule reads a field, look at one live row first (count rows with the field). Make the fake command return the same keys as the real one.
