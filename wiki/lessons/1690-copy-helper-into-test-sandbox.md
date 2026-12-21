# Lesson: a new import in a tool breaks every test that copies the tool alone (#1690)
Topics: testing shell-and-scripts

Tests that copy a tool into a temp dir list its helper modules by hand. When you add `import X` to the tool, add X.py to those cp lines too. Find them with `grep -ln "cp .*TOOLNAME" tests/*` and run each. Here 5 tests failed at once with "No such file" on logs, not an import error: run the tool by hand to see the real error.
