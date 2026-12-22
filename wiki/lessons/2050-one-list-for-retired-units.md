# Lesson: when a job is retired on purpose, keep the retirement in one data file that both the remover and every checker read (#2050)
Topics: deploy-and-services testing

#1874 folded six timers into cleanups.timer and removed them in the installer, but the QA watch (tools/write-qa-notes) still looked the old names up and held a 24 h note with "check-disk-usage.timer is not installed here". The fact "X now runs inside Y" lived only in installer loops.

Fix: modules/claude/continuous-work/retired-units.txt (OLD NEW CARD). The installer's disable loop and the QA check both read it, so a new retirement is one line and cannot drift between them.

Check: tests/test_write_qa_notes.py (retired + new active -> ok, retired + new missing -> flagged, unknown -> "not installed here").
