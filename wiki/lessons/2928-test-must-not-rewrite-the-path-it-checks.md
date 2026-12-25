# Lesson: a test that rewrites the path it checks can never catch a wrong path (#2928)
Topics: testing deploy-and-services

Wrong: the OnFailure unit tests ran each ExecStart line after a sed
that swapped `%h/claude-setup-public` for the repo, so the units
pointed at a clone the server does not have and every test passed.

Rule: map only `%h` to a fake home whose `claude-setup` links to the
repo; never rewrite the rest of the path. A guard
(tests/test_unit_paths_exist.sh) checks every `%h/claude-setup/X`
in a unit is a real repo file.
