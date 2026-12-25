# Lesson: a non-deterministic gate must judge a text once; later readers reuse the kept verdict (#3022)
Topics: testing

The replies shadow drafter ran tools/check-claims on a reply, and compare ran it again on the same text. The gate is not deterministic, so drafts that passed the drafter counted as unsafe in compare (gate FAIL: 41 unsafe). Fix: the first judge writes its verdict into the shared verdicts file (same sha256 key, atomic write) and the second reads it. A timeout or crash is not a verdict, so it is not kept.

How to apply: when two stages run the same flaky check on the same input, share one keyed cache written by the first stage, and test the count of check calls through the whole pipeline, not each stage alone.
