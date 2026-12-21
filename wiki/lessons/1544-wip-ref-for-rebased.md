# Lesson: a stop-time save must never fail on a rebased branch: push it to a backup ref (#1544)
Topics: workers shell-and-scripts

A plain push of a rebased branch is refused as non-fast-forward, so the stop reported "NOT SAVED" though the work was safe locally. Force only on a separate `wip/BRANCH` ref, never on the PR branch. A mutation test needs a diverged second save: a first save to a new ref succeeds even without `--force`.
