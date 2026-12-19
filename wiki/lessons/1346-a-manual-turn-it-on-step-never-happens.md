# Lesson: a "turn it on" step that lives only in a README never happens; ship an installer (#1346)

#524 added review-rcas with its timer and a README section "Turn it on (the PR does not)": four manual commands. Nobody ran them, so the weekly RCA review never ran and the QA watch kept noting the missing timer. Every sibling monitoring module (#7, #535 family) has an `install-*.sh`; this one did not.
- Rule: a module with a unit file ships an idempotent `install-NAME.sh` and a test with a fake HOME and fake `systemctl`. A manual copy list is not an install path.
- The installer still needs a person to run it once (user session); the PR cannot enable a timer on a host.

Topics: deploy-and-services shell-and-scripts
