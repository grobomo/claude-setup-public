# Lesson: a "Needs the manager" decision on a merged PR needs its own build card (#2031)
Topics: workers board-and-github
<!-- Index: Lesson: a manager-step decision needs a build card (#2031) -->

PR 1781 (deadman hc: channel) merged with one question in "Needs the manager": one Healthchecks check per alert key or per alert type. The merge sweep opened manager card 2031 for it. Deciding on that card builds nothing: the PR is merged and its worker is free. The code on main still made one check per outage (`slug = hc_slug(key)`, keys are timestamps).

Check: when a manager-step card holds a choice, decide it, then file the build as a p0 or worker card with the rules and tests (here board card 2046), and close the step card through Verify with a pointer to it.
