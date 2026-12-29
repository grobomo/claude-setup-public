# Lesson: give each quoted repo line its own Evidence entry and tag, so the gate needs no model pick (#4122)
Topics: board-and-github wiki-and-docs
<!-- Index: Lesson: each quoted repo line gets its own Evidence entry (#4122) -->

A fact written as PATH:LINE says: "QUOTE" is checked in code when the post has an Evidence entry PATH:LINE and the tag (evidence N) right after the quote (#4084). The planner starter now reads the line itself (QUOTE 20 or more characters, on that line), adds the entry and the tag; a quote that is short or not on its line gets neither and one log line. Before, the gate's model had to pick an entry and answered "no evidence entry" (#1728).
