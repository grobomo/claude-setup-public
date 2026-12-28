# Lesson: an exit check prints one ok or FAIL line per part and runs every part, so one broken part is named and not hidden (#3832)
Topics: console-runner

A run-done check that stops at the first failure hides the others. Run all parts, print one line each, exit 1 if any failed. Test each part by breaking only that part and asserting exactly one FAIL line naming it (the cut survey case first failed because the received copy also differed: build the copy from the broken log).
