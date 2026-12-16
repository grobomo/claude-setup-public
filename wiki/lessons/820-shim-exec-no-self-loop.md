# Lesson: a PATH shim finds the real tool by file identity (#820)

A wrapper named like the tool (gh) on PATH must skip itself by `realpath` of the file, not by directory name: a symlink or a second PATH entry would otherwise exec itself forever. `os.execv` (not subprocess) keeps stdin, stdout and the exit code for free. Test the loop on purpose: a mutant that loops hangs, so run mutation tests under `timeout`.

Check: `bash tests/test_gh_shim.sh` (S6, S7); mutate the `!= me` test and the run fails or hangs.
