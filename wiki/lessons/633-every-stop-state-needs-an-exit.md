# Lesson: every "try again next tick" state needs an alert and a manual exit (#633)

A sweep that answers rc 2 "next tick" is only safe if the state can change on its own. A refused auto-review never changes (nothing re-runs it), so PR 410 waited forever, silently, and the manager's approval path (#606) was checked only after a review that did not exist.

Check: for each "wait" branch in a timer tool, ask what event ends the wait. If none is automatic, add one alert per head and make sure the manual approval is read in that branch too.
