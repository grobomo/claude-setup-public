# Lesson: a wiki code-width check needs an allow-list for accepted records, not edits (#2767)
Topics: wiki-and-docs
Accepted decision records are never edited, so a width rule (38 columns in code blocks) lists the three that already exceed it in tools/check-wiki-code-width instead of rewriting them. Worker tokens cannot push .github/workflows changes, so the one-line workflow step goes in the PR body (#438).
