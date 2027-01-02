# Lesson: a per-host call log is a sample, not the fleet total; measure every host before picking a cut (#4943)
Topics: board-and-github

The manager host logged 16822 gh calls a day; a worker host logged 3301, with a different order below the top caller. calls.tsv also counts calls, not GraphQL points, so a cheap call made often and an expensive call made rarely look alike. Before choosing what to cut, collect every host and log points per call.
