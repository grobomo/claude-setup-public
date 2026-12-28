# Lesson: a runner must run the profile checker itself, not trust that someone did (#3845)
Topics: security

A checker tool that nobody calls protects nothing. run_survey.py and run_change.py now run tools/check-console-provider first: an empty deny_labels (allows every click) is refused with exit 2 before anything is written. Install the checker next to the runner, and test the gate by mutating it away.
