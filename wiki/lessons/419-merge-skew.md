# Lesson: two green PRs can make a red main (merge skew)

PR 212 (#421) renamed the `SPEAKERS` list to the pattern `SPEAKER_RX`. PR 204 (#419), branched earlier, added new code that used `SPEAKERS`. Each PR passed CI on its own base. Merged one after the other, `secretary say '#9' --as L2 ...` crashed with NameError on main.

Rule: before merging a PR by hand, check whether main moved since its CI run and touched the same files (`git log HEAD_SHA..origin/main -- FILES`). If it did, rebase and rerun the tests before merging.

Check: `tests/test_secretary_say.sh` F1c-F2 pass on main.
