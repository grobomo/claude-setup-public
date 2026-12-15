# Lesson: a memory note did not stop the manager's raw `gh comment`; only a hook did (#605)

The manager kept running `gh issue comment` and `gh pr comment` by hand, which skips the secretary queue and the `manager: changes` marker. A memory note and a rule in the instructions were already in place and were still ignored, so the habit came back in secretary items 1626, 1694, 1700 and 1701. A PreToolUse hook (`deny-raw-gh-comment.py`, installed by `install-continuous-work.sh`) now denies the command and names `tools/secretary say`. It guards against the habit, not against a determined bypass (`bash -c "gh pr comment ..."` is not caught).

Source: secretary items 1626, 1694, 1700, 1701; card #605; PR #417.

Check: for a rule that must hold every time, ask whether a hook can enforce it. If the same slip shows up twice despite a written rule, add the hook; do not add another note.
