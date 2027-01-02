# Lesson: a twin check must skip cards whose work is merged, and its test data must include them (#4760)
Topics: board-and-github testing

A card in Verify or on the QA watch list is still open, so the twin check (tools/board find_twin) counted it, and every follow-up to merged work was refused as a twin. The #3941 replay test only had unmerged pairs, so it passed while the in-use rate did not change (RCA 0182).

Check: when a filter is tuned on replayed data, list the classes of real false positives first and make sure each class has a fixture.
