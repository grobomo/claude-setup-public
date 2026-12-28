# Lesson: every console runner that ends a session must log out and re-check it, and its summary must demand that last line (#3805)
Topics: testing

run_survey.py closed its console session (#3654) but run_change.py did not, so a change run could leave the console logged in and the summary accepted it. When one runner gains a close step, check its sibling runners and their summary tools in the same sweep, and test the "console keeps the old session" case (exit 2, last line "session still open") on each (#3805, #1199).
