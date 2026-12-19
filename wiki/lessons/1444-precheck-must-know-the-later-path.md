# Lesson: a "would it merge?" pre-check must also pass PRs that a later step merges another way (#1444)
Topics: workers board-and-github

The merge train refreshed a behind PR only if the `self-merge-pr --dry-run` passed. A protected PR never passes it (gate 3: "protected path"); it is merged later by `tools/hand-merge-pr` when it has a Manager: OK. So approved protected PRs were never refreshed and starved behind main (PRs 1059, 1083, 1134, 1140).

Rule: when a gate decides "worth spending a slot on", list every path that can merge the item afterwards, not just the main one, and test each with a fake that is behind.
