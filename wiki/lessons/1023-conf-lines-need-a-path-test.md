# Lesson: nothing failed when a tool was deleted but its local-tests.d line stayed, so add a path-exists test (#1023)

Dead-tool hunts by `git grep` of the file name miss two things: python modules imported without `.py`, and conf data files read by glob. Check the stem too. A conf line for a missing file was not caught by any test until tests/test_conf_paths_exist.sh. Source: #1023.
