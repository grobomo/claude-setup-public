# Lesson: derive per-turn labels by replaying the log, not by adding a store (#4522)
Topics: comms-app

A topic key computed by a pure function over the existing chat log needs no migration and no model call, and old rows get keys too. Gotcha: the render function must get the rows from BEFORE the current turn, or the "gap since last turn" reads 0. Check: tests/test_chat_topics.sh (a mutant that drops the gap or the index filter fails it).
