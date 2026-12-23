# Lesson: a "due" list in the start facts may already belong to a timer; read the timer's journal before doing the items by hand (#1728)
Topics: workers deploy-and-services

The SESSION FACTS at 03:35 CST listed ten cards as "QA note due", with the hint to write each note by hand. Before writing any, the manager read the qa-notes journal: `journalctl --user -u qa-notes.service`. All ten got "note posted" at 03:42 from the timer's own run. Ten hand notes would have doubled the timer's notes.

The list was right when it was made; the timer works through a backlog with a time budget ("left for next run (budget)"), so a card can be due at one look and noted at the next.

Check: before doing a listed item by hand, ask which timer owns it (`systemctl --user list-timers | grep NAME`) and read its last run in the journal. Hand work is for what the timer refuses (for qa-notes: "no note, N finding(s)", which also queues a secretary alert).
