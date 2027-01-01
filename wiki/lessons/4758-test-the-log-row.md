# Lesson: when a loop drops several things, test that the log names each one and its own reason (#4758)
Topics: testing

A split-and-retry loop (post_parts) skipped parts with "part of N not posted" and the row kept only one refusal text, so a tick with two differently-refused parts was undiagnosable. Check: a test that makes two parts fail for two reasons and greps the row for both.

Second point: a test that quotes origin/main breaks inside a run-mutation copy (no remotes), and its mutation lines fail quietly. Give the copy the ref it needs instead of skipping.
