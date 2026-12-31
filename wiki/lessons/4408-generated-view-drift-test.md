# Lesson: a derived page stays true only with a generator plus a test that compares it to a fresh render (#4408)
Topics: wiki-and-docs testing

A page built from another page (here the org chart view from agent-org-chart.md) drifts the first time someone edits the source and forgets the copy. Make the generator take the source and output paths as arguments and give it a `--check` mode that renders in memory and compares; the test then runs `--check` on the real files and on a hand-edited copy (it must fail there), so both "drifted" and "test cannot see drift" are caught. Parse part names with `.+?`, not `\S+`: one source name had a space ("merge sweep") and a mutation to `\S+` dropped it.
