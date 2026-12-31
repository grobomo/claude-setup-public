# Lesson: a refused approve is a send-back, and an unparsed line is a finding (#4620)
Topics: review

A reviewer that exits 3 on a refusal leaves the PR with no verdict, so the worker never learns why. Turn the refusal text into a "changes" fix. A line a parser skips silently (a malformed gsu-file line) hides what it was meant to check: report it.
