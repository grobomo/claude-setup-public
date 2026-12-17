# Lesson: when the app's wording grows, update the UX check regex too (#933)

#812 added " (reason)" to the idle line ("idle since 20:48 (no cards queued)"). The `now-why-line` check in tools/snap-live-app still ended its regex at the time, so it failed on every idle worker and opened card #933. The test only fed the regex the old texts.

Check: build the test texts by calling the app function with the new field set (as T4b4 does), not by typing strings. Then the test follows the app.
