# RCA: A reply line with two facts tagged to two entries was judged agains...
<!-- Index: RCA: A reply line with two facts tagged to two entries was judged agains... || #4600 -->

## Symptom
A reply line with two facts tagged to two entries was judged against one entry with the whole line

## Timeline
Found while reading check-claims for #4600: claim_line (#4252) returned the whole reply line for the model verdict.

## Cause chain (5 whys)
1. A line with facts tagged (evidence 1) and (evidence 2) was refused.
2. Each fact was judged with the whole line as the claim, against one entry.
3. Entry 1 cannot hold fact 2, so the verdict was no.
4. claim_line fixed the claim text to the whole line to stop wording drift (#4252) and never considered several tags.
5. No test had a line with two tagged facts.

## Why tests missed it
The tag tests used one fact per line; two tags only tested which tag was picked (#4114).

## Why nobody noticed sooner (missing alarm?)
A refusal reads as a false claim; nothing counts refusals of lines with two tags. Card #4600 asks to count them for 7 days before and after the merge.

## Fix
claim_line cuts a line with 2+ tags at the tags: the text after the previous tag up to the tag after the quote. One tag or none keeps the whole line. Cutting beats judging all entries together: no fact can pass on another fact's file.

## Prevention
tests/test_check_claims_evidence_tag.sh: two true facts in entries 1 and 2 pass, a false second fact is refused; the mutation that returns the whole line fails the passing case.
