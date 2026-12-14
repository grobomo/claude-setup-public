# Lesson: a timer that rolls back must remember what it rejected (#289)

A deploy timer that resets to the old commit sees the same bad commit on its next run, deploys it, fails, rolls back and alarms again, every 5 minutes. Fix: record the rejected SHA and skip it; a newer commit is tried. I first wrote a "card already opened" list for the same reason, and a mutation test showed it was dead code: the reject list already covers it. Delete a guard the mutation proves unreachable.

Check: `bash tests/test_deploy_main.sh`, "rejected commit: one card, one alarm, no retry".
