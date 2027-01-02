# RCA 0192: session facts asked for QA notes a tool already posts
<!-- Index: RCA 0192: QA watch asked hand notes (#4777) -->

Symptom: at 12:52 CST on 2026-12-30 session facts showed 4 cards "QA note due" (#4095, #4115, #4116, #4096) with the line "note due: write a short status to FILE, then board qa-note N -F FILE". A write-qa-notes dry run found nothing for all 4: the hourly job would post them itself. Since 2026-12-28 the manager made 125 qa-notes calls (about 55 min) by hand (#4335).

5 whys:
1. Why hand work? The facts line told the manager to write the note.
2. Why that line? It predates tools/write-qa-notes (#1076) and was never updated.
3. Why not updated? #1076 added the poster but did not touch the reader-facing hint; no test tied the hint to who does the work.
4. Why did nobody notice? The line looked correct (the note was due); the last run (12:11) was before the first came due (12:12), so the cards sat due for up to an hour.
5. Why did the system allow it? Session facts had no view of write-qa-notes state (.last, alerted.json).

Fix (#4777): the QA watch now says "posts by itself at about HH:MM" for clean cards, "needs the manager: #N: FINDING (alerted)" only for cards in write-qa-notes.alerted.json, and "write-qa-notes stale since HH:MM" when the last run is over 2 h old. Test: tests/test_session_facts_qa_auto_note.sh.
