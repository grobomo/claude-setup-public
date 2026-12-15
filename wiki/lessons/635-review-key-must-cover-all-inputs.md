# Lesson: a saved verdict must be keyed on everything the verdict read (#635)

The auto-review read the PR head AND the PR body, but the saved
review was keyed on the head only. A body-only fix left the key
unchanged, so the old "changes" verdict stayed and the router
burned fix runs (RCA 0023, rca/0023-auto-review-body-only-fix.md).

Check: for any cache or saved result, list every input it read;
if one is not in the key, write a test that changes only that
input and expects a new result.
