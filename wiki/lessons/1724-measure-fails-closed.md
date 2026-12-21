# Lesson: a measure tool prints null, never 0, when it cannot decide (#1724)
Topics: workers testing

A "manager actions" count of 0 is the good result, so a failed gh call or a broken tier S check that printed 0 would hide the very thing the number watches. tools/measure-manager-actions prints null when gh fails, the JSON has the wrong shape, or check-protected-paths exits with a usage error (#1420).

Check: the fixture test has one case each for gh failure, bad JSON, wrong shape and a missing CODEOWNERS, all expecting null.
