# Lesson: a pin conflict has one right answer, so a script can resolve it (#4108)
Topics: queue

When two PRs edit pin lines (sha256 of a file) in one steps file, git sees a conflict but the answer is computed: take main's lines, then hash the merged file. Guard it: refuse unless every conflicted line is a pin line, and run the pin test before any push.
