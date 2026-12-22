# Lesson: a Healthchecks check auto-created by a ping keeps the default 1 day + 1 h period, so an alert-only check must be pinged on quiet runs or it emails "late" (#2024)
Topics: deploy-and-services testing

Healthchecks can create a check on the first slug ping (`?create=1`), but "it is currently not possible to specify a custom period, grace time, or other parameters through the ping URL" (healthchecks.io/docs/autoprovisioning/). A check used only to raise one alert therefore goes "down" a day after its last ping. With only a ping key, the fix is a success ping on every run for each check with no open alert; the other fix (long period) needs the management API key.

Also: when two code paths share one exact line, a `run-mutation` on that line stops working ("OLD found 2 times"). Keep mutated lines unique, or re-run the full mutation list after copying code.
