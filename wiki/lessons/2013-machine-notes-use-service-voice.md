# Lesson: a fixed machine note must post with the exempt service voice, not ask the LLM judge (#2013)
Topics: testing
<!-- Index: Lesson 2013: machine notes use the service voice || write-qa-notes was judged "unclear" and stayed due -->

write-qa-notes posted through `board qa-note` with the default voice, so check-claims (an LLM) judged a fixed note and kept answering "unclear": 56 failed starts a day. Fixed machine text posts with `--as "L4 service"` (exempt in the gate, #1823); a hand note stays judged. Test it through the real gate poster name with a judge that always refuses, and mutate: drop the voice, the test must fail. Also list the poster in tests/claim-gate-posters.txt.
