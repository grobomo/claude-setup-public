# Lesson: when folding a unit into a runner, carry its Environment lines over (#1897)
Topics: systemd

A folded check lost the old service's PATH and GH lines. Set them in the wrapper (cheap, testable) so it works under any runner.
