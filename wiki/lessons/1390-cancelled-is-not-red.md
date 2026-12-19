# Lesson: a cancelled CI run is an infrastructure signal, not a code fault (#1390)

Topics: workers board-and-github

A CANCELLED check says nothing about the code (runner backlog, superseded run). Treat it as "rerun once", never as red: a fix run cannot change the outcome and burns the PR's fix budget.
- Keep the once-per-head record on disk (route-rerun/pr-N-HEAD12) so a second cancel cannot loop.
- Write the marker only after a rerun succeeded, so a gh error retries.
- Merge gates stay strict: cancelled is still not green.
