# Lesson: a state snapshot cannot give durations; log the diff when you replace it (#2168)
Topics: general board-and-github

Check the existing records first: board-snapshot.txt has only the current column, so enter and leave times did not exist. The smallest emitter diffs old against new at the two places that replace the file and appends one line per change. Gotcha: log before the replace, or the diff is empty; never let the logger raise into a board move.
