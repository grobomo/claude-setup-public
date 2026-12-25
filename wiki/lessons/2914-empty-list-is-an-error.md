# Lesson: a check that compares two lists must refuse a list that shares nothing with the other (#2914)
Topics: security

An empty or wrong repo list made the leak scan's inventory check report "in projects.md but no topic" for repos that were fine. A list with none of the documented names is a broken listing, so the scan stops with an error (exit 2) instead of printing drift. Also call repo tools by their path from the script's own location, not by name on PATH.
