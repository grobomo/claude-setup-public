# Lesson: verify a cache's change signal live before trusting it (#813)

The board delta cache reuses a row when the issue's updatedAt is unchanged. Is that safe for the Priority field? Checked live on #815: setting Priority moved updatedAt from 16:27:20Z to 16:28:47Z, so a Priority change is seen. A Status move on the project does not bump the issue (noted in the PR), so the cache also compares the item's own updated time.

Check: for each field the cache serves, change it on a test card and watch the signal move.
