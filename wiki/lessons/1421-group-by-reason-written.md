# Lesson: tag a file by the reason it was written, and let timers inherit from the job they start (#1421)
<!-- Index: Lesson: tag a file by the reason it was written || #1421 -->
Topics: wiki-and-docs

When sorting a flat tools folder into groups, a rule "one group per file, the main reason it was written" settled every doubtful file in seconds; timers and tests had no reason of their own, so they inherit from the job or tool they belong to. A generated table plus a script that fails on any unlisted file (the draft run caught `gh-shim`, a directory) beats counting by hand: the card said 133 scripts, the real count was 130 files plus 3 directories.
