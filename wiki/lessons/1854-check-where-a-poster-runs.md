# Lesson: before routing a poster through a tool, check where it runs and what it can post (#1854)
Topics: security testing
<!-- Index: Lesson 1854: check where a poster runs before routing it through secretary -->

A card said "route all 6 raw-gh posters through secretary say". Only 2 fit. `say` posts comments only and needs the secretary on the host. A poster that runs on GitHub Actions, makes labelled or assigned issues, or looks up its own comment by exact body (say adds a speaker tag and queues the post) would break. Read each poster's runtime and exact gh calls first; convert the ones that fit, and write the real reason for each one that stays exempt.
