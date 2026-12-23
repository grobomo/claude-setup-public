# Lesson: a file a steps file pins must select that steps file's test (#2488)
Topics: testing

A pin only protects if the test that checks it runs when the pinned file changes. tests/test_queue_steps_tests_mapped.sh asks `tools/run-local-tests --list PATH` for every gsu-file path. Where a test loops over a folder, add one folder line to the conf instead of one line per file.
