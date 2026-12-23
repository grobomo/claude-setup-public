# Lesson: to compare texts without keeping them, keep a hash, and for pattern checks keep only the matched parts (#2297)
Topics: security testing

- duplicate-post only asks "same body on the same issue?": a sha256 answers that exactly, so the producer stores no text at all.
- bad-post needs real text for its rules, so the producer keeps only the parts each rule reads (flag word, ask marker, placeholder, last 100 chars). Gotcha: a cut tail can start a regex anchored at `^` that the full text never matched; prefix the tail ("...") so it cannot.
- Test it: put a unique private word where the filter must drop it and grep the output for it; then mutate the filter to keep the full body and see the test fail.
