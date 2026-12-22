# Decision 0162: deploy-main runs only installers that opt in (#1900)
Topics: deploy-and-services
<!-- Index: Decision 0162: installer re-run opt-in || deploy-main passes ARGS from a marker, never "install" -->

## Context
deploy-main ran every changed or new-unit installer as `sh INSTALLER install` (#1886). Many installers reject that (install-role-agents.sh prints usage, exit 2) or misread it (install-weekly-report.sh takes a JOB name). The re-run failed and old timers stayed live.

## Options
1. Run with no arguments: installers needing arguments (OWNER/REPO, JOB) fail or misbehave.
2. Opt in with a marker line `# deploy-rerun: run [ARGS]`; unmarked installers are skipped.
3. Skip installers needing arguments and file a card.

## Choice
Option 2. About 40 installers exist and most need arguments or root, so a default run is unsafe; an installer that needs an argument is never run with a wrong one. Skipped new-unit installers log "run it by hand". `# deploy-rerun: no` still works (no marker = skip). tests/test_installer_rerun_marker.sh dry-runs every marked installer.

## Consequence
Only install-role-agents.sh is marked now. Mark others when their re-run is known safe.
