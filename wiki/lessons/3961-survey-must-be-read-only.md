# Lesson: a valid hash chain proves the log is untouched, not that the session was read-only (#3961)
Topics: workers testing

survey_summary.py checked the chain, the target line and the ending, but a survey that had clicked or typed still passed. The summary must also scan the actions and refuse "click " and "type into " lines.

Check: tests/test_console_survey_summary.sh re-chains a log with such a line and expects exit 2.
