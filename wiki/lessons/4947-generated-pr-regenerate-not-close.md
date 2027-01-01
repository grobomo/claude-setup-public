# Lesson: a generated PR that conflicts is regenerated, not closed, and a daily job covers "since the last success" (#4947)
Topics: clock

Closing wiki-daily PRs on a failed rebase lost two days of pages because the job only looked at today's merges. Rebasing generated text is the wrong repair; run the generator again on current main and force-update the branch. Check: the update-wiki-daily test has a missed-day case and a regen case (RCA 0223).
