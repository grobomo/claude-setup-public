# Lesson: a length floor meant for fragments must not apply to a quote of a whole line (#4828)
Topics: board-and-github testing

- The claim gate asked 10+ chars for any whole-line copy (#2468) to stop short fragments matching by chance. A reply line that is only a quoted whole kept line (`"MERGED"`) cannot drop a word, so the floor only sent it to a judge that said no.
- Rule: decide a length floor by what the check can get wrong. Whole line, in quote marks: 2 chars is enough. Test with the shortest real output (a `gh ... -q .state` kept file is one word).
- Source: wiki/rca/0202-claim-gate-bare-status-quote.md, tests/test_claim_gate_bare_status_quote.sh.
