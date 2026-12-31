# Lesson: a behaviour rule changes nothing until a lint lists the code paths it applies to (#4464)
Topics: board

The 13:28 rule "workers verify, not the user" lived in a note for 5 h while 13 files kept asking the user to test (RCA 0109). A lint with an allowlist (PATH and the card that removes it) makes the debt visible and stops it growing: new paths fail pre-push, removed ones print a note to drop their line.
