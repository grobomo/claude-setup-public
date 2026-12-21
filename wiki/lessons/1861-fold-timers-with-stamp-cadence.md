# Lesson: fold timers with a minutely tick plus per-job stamp files (#1861)
Topics: deploy-and-services

A systemd timer cannot hold several cadences for one service. Fire the fastest cadence and let the script skip jobs not yet due, using a stamp file per job (with a few seconds of slack, since a minutely timer jitters). Stamp before running so a crash does not retry every minute. Run each job in its own `if ! timeout ...` so one failure never stops the rest, and exit 1 at the end so OnFailure= fires. Keep the old unit files in the repo until the manager disables them, or `tools/inventory-timers --plan` cannot print their disable commands.
