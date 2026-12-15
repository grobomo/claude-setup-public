# Lesson: a drift check needs "not installed" and "not ours" cases in its tests (#529)

`check-unit-drift.sh` compares installed user units with the module copies. The easy cases (identical, changed, drop-in) are not enough: a module unit that is not installed is not drift (many modules are optional), and a drop-in dir for a unit that is not from modules/ is not ours to alert on. Both are tests (3 and 5). Same basename can exist in two modules, so "equal to any module copy" is the safe rule. Fixture dirs plus a HOME override keep the test off the real ~/.config.

Check: run the test, then flip `cmp -s` to `! cmp -s` with tools/run-mutation; tests 1 to 3 must fail.
