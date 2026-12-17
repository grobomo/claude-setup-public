# Lesson: a test fake for `gh` must branch on the subcommand, or a new call reads the old fixture (#1213)

Adding a second `gh` call (`pr list`) to a script whose test fake printed one fixed JSON made the new call parse CI-run rows as PRs. Branch the fake on `$1` and give each call its own fixture. Also test the zero case (idle) with a window that moves the fixtures out of range, not by deleting them.
