# Lesson: to keep a review across a rebase, compare patch-ids of the PR's own diff, not commit ids (#1334)

Topics: workers testing

A review pinned to a commit id dies on every update-branch. `git diff $(git merge-base C main) C | git patch-id --stable` is the same for the same change on any base, and differs when the PR (or an overlapping main change) differs. Gotcha: fetch both commits first and fail closed on any git error. Test with a real temp git repo (origin + clone), not mocks.

Check: bash tests/test_guard_carry_ok.sh
