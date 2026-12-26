# Lesson: a default source tool should keep "no source" (3) apart from "failed" (1) (#3141)
Topics: pain

The producer's default tool exits 3 when nothing records the data yet and 1 when a read fails, so a missing source never looks like a broken one. Test both codes, and mutate the mapping to prove it.
