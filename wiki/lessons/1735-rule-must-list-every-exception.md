# Lesson: a "never do X" rule in a how-to must list every step that does X, and a test must pin it (#1735)
Topics: docs

The quickstart said "the only things you type are step 5 and short answers", yet step 10 told the reader to edit a pasted box and steps 3 and 6 ask for a passphrase and password. A cold read flags such a clash as a guess point. List each exception in the rule and grep for the wording in the docs test. A second cold read still finds about 20 smaller points: each round shrinks the list, so cut the follow-up by what a reader cannot recover from.
