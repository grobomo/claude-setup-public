# Lesson: a UX check that compares a count must count the same things the app counts (#932)

The live-app check `counts-match` failed with "Now: says 2, shows 4". The app was right: its header counts card rows (`li`) only (filter(), #643). The check counted every visible sibling after the header, so the two why-lines (`div.wy`, added later by #650) made 2 cards look like 4. Nothing in the app was broken; the check drifted when a new kind of element joined the block.

**Lesson:** when a check compares "the number shown" to "the things under it", copy the app's own definition of a thing (here: `li`, not a header), not "any visible element". A new decoration (a why-line, a block, a divider) then cannot break the check. Before fixing the app after a count check fails, read how the app counts.

Check: the browser tests T5j/T5k in modules/comms-app/tests/test_snap_live_app.py (a Now block with a why-line and worker blocks) pass; T5s guards the rule without a browser.
