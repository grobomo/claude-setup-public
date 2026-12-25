# Lesson: when one tool writes a marker and another gates on it, both import one rule file, or the gate drifts (#3032)
Topics: workers testing

The broker writes "Query: r/SUB: TEXT" after its own normalization (sub default, leading dashes cut, 200 chars). A merge hold that re-parsed the PR body with its own regex would miss a normalized query and hold forever. tools/reddit_hold.py now holds parse() and queries() for route-prs, the broker and the sweep (#3032, lesson 1259). Also: compare against the newest non-merge commit, or the sweep's own update-branch releases the hold (#1541).

Check: grep the regex in tools/; it must appear only in the shared file.
