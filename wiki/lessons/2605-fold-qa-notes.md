# Lesson: folding a unit that the installer loops over needs the loop edited, or its test breaks (#2605)
Topics: workers testing

qa-notes.service/.timer were named in two install-continuous-work.sh loops and in test_install_units.sh checks 2j and 9i. Deleting the unit files alone makes the installer write an empty service and fail the copy, and check 2j fail. Fold = job + manifest + retired-units.d line + delete the units + drop the name from both loops + flip the install test to "not installed". The job moves from 10 to 15 min (one clock tick); the tool's own 55 min gate keeps notes hourly. The old MemoryMax/TimeoutStartSec are gone: the job uses nice, flock and WQN_BUDGET=240 under a 300 s timeout.

Check: `bash tests/test_clock_job_qa_notes.sh`.
