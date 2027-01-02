<!-- Index: RCA 0163: claim gate allowed an (evidence N) ref with no entry N || #4673 -->
# RCA 0163: claim gate allowed a dangling (evidence N) ref

Symptom: a post with "(evidence 1)" and a blank "1. " line (or no entry 1 at all) passed tools/claim-gate when it had no trigger word (#4673, part of #1728).

Cause chain (5 whys):
1. Why did it pass? check() only ran entry_problems() on the entries it found; no rule tied a ref in the body to an entry.
2. Why no tie? split() flattens entries into tokens and drops their numbers, so the gate cannot see which N exists.
3. Why was a blank "1. " not caught? split() needs a non-space after "1. ", so a blank line ends the section silently.
4. Why not caught with a trigger? Then the check-claims hook mapped refs, but the no-trigger path (#2707) skips the hook.
5. Why no test? Tests built posts from good entries; none had a ref without its entry.

Why it is not a big problem today: a dangling ref is a broken citation, not a false claim by itself; most such posts also have a trigger word and reach the hook.

Fix: dangling_refs() in tools/claim_gate.py runs before the trigger branch on every path. Test: tests/test_claim_gate_dangling_ref.sh (3 of 5 checks fail on old main).
