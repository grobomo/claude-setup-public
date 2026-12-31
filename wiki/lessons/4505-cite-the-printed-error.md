# Lesson: when a fix rests on a printed CI error, quote that error and its run in the code comment, not a paraphrase (#4505)
Topics: testing

PR 4027 changed `podman exec -u cust` to a numeric uid:gid with the comment "exec -u NAME failed on CI". The review read that as a guess, because the PR body still called the cause unknown. The evidence existed: the failed local-tests run at f168f1b printed `Error: unable to find user cust: no matching entries in passwd file` in its 5b output (https://github.com/grobomo/claude-setup-public/actions/runs/52924597824), and the run at 430ee26 with the numeric uid passed (https://github.com/grobomo/claude-setup-public/actions/runs/52927157289).

- Print first, then fix in a later commit, and say in the PR body which printed line the fix answers.
- The before/after CI runs are the test that fails without the change; link both.
