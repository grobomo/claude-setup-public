# Lesson: a UX check can compare the page with the data behind it, not only the DOM with itself (#3517)
Topics: comms-app testing
<!-- Index: Lesson: check the page against the data (#3517) -->

The DOM checks in tools/snap-live-app only saw the page, so a chip that said "Alarm OK" while two workers sat idle passed every check. alarm-honest reads the router's tick log on the host and compares it with the chip text the browser collected (`_chips` in the result). Keep the comparison on the host: the browser container mounts only the script, not the state dir.
