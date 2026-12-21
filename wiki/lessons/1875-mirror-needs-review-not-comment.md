# Lesson: the guard reads reviews, not issue comments, so mirror an OK as a PR review (#1875)
Topics: guards outbox

The guard lists /pulls/N/reviews and matches commit_id to the head, so an issue comment (outbox gh_target) never counts. Post with `gh pr review --comment`, and test by feeding the produced body to the guard's own check().
