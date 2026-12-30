# Lesson: a probe that failed is not a probe that found nothing (#1841)
Topics: deploy-and-services shell-and-scripts

`systemctl --user show` exits 0 with LoadState=not-found for a missing unit. A non-zero exit means systemctl could not answer (dead user bus). Treat it as a third state, "unknown", never as "absent": the old code fell through to the system scope and told 36 cards "not installed here".
