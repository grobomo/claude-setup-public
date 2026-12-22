# Lesson: a test that copies one module dir breaks when that module starts importing a sibling dir; grep for copies before adding the import (#1992)
Topics: testing shell-and-scripts
<!-- Index: Lesson: copied module needs its sibling imports (#1992) -->

Context: #1992 made modules/pain/responder.py import modules/hub/client_env.py through `../hub`. Two places copy modules/pain alone into a temp dir (tests/pain/test_rca_cases.py and tests/live/run-pain-scenarios-worker.sh, for the wrong-owner proof). In the copy the import failed, the responder exited non-zero, and an unrelated scenario (0014) turned red. The failure looked like a logic bug, not an import error.

Rule: before a module imports from outside its own directory, run `grep -rn "copytree\|cp -r" tests tools | grep MODULE` and copy the new dependency in each hit. Also check a baseline on origin/main in a separate worktree: it shows at once whether a red test is yours.
