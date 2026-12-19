# Lesson: a gate keyed on a head sha must survive a branch update by patch-id (#1522)
Topics: merge

The merge chain updates an approved PR's branch, so the new head has no .ok file. Any alarm or gate that looks up the approval by head sha alone then calls the PR unapproved. Reuse the guard's patch-id carry (`carries`) instead of copying it, and fail closed on any git error.
