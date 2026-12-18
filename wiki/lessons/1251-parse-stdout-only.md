# Lesson: parse JSON from stdout only; fakes must print stderr noise too (#1251)

hand-merge-pr's CI check parsed `gh pr view --json` output joined with stderr. The real gh prints a "hint:" block on stderr, so every hand merge failed closed ("CI state unreadable"); the tests passed because the fake gh was silent on stderr. Keep stderr apart from anything you parse, and make fakes write realistic stderr noise.
