# Lesson: an LLM that extracts claims must quote them, and the code must check the quote (#1664)
Topics: testing workers

The claim check (#1608) asked a small model to list the claims in a reply. On a reply made only of requests it invented claims ("I have not yet read the file") and the gate refused 45 of 50 checks. Fix: each claim carries a verbatim quote and the code drops any claim whose quote is not in the reply (whitespace-normalised). A model cannot invent text that must appear in the input. Also take the first {...} object from the answer (fences and prose around it are common) and retry once on a parse failure before failing closed.

Check: tests/test_check_claims.sh has the requests-only fixture, an invented claim, a fenced answer, a flaky first answer and a real false claim that is still refused.
