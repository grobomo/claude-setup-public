# Lesson: when two kinds share one list, put the kind in every key built from an id, because their ids overlap (#4286)
Topics: comms-app testing-and-ci
<!-- Index: Lesson: put the kind in keys when ids of two kinds overlap (#4286) -->

Sticky notes count from 1 in the notes chain; routed requests use secretary item ids, which also start at 1. A pain subject made only from the id ("note-1") would merge note 1 and request 1 into one pain, so one overdue item would go silent. The subject is now "note-N" or "request-N" (modules/comms-app/note_case_watch.py, subject()).

The test makes the clash on purpose: the request uses the same id as the note. A mutation that drops the kind from the subject is then caught (one pain instead of two).
