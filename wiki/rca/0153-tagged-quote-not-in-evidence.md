# RCA: a tagged quote that is not in its cited evidence entry went to the model (#4632)
<!-- Index: RCA: tagged quote not in its evidence entry || fixed in #4632, part of #1728 -->

Found: 2026-12-31, planner draft dl-269c153b. Part of #1728.

## Symptom
The PR 4032 send-back: three quotes were tagged "(evidence 1)", but entry 1 was an unrelated kept file. The gate log said "allow claims 0 verbatim 0": no quote was proven and no claim was checked.

## Cause
In prepass (tools/check-claims) a pure-quote line with a valid tag whose quote failed quote_ok was simply kept and handed to the model. The line was then reworded or dropped by the extractor, so nothing tied the quote to the entry the tag named. A tag is a claim ("this text is in entry N"); code can check it, so it must not depend on a model.

Why the wrong file: the author picked the evidence file with `ls -t` (newest first). Another writer produced a newer file between the listing and the use, so entry 1 was that writer's file. A newest-file pick races any other writer; name the file by its path instead.

## Fix
- prepass refuses a pure-quote line with a valid tag whose quote is not in entry N: "quote not in evidence N: TEXT", no model call.
- Same for a PATH:LINE says span whose text is nowhere in entry N. Text that is on a neighbour row or too short still goes to the model (#4133).
- Untagged prose, a tag with no such entry, and unresolvable evidence are unchanged.
- tests/test_check_claims_tagged_quote.sh: right file passes; wrong file refuses with 0 model calls; untagged prose still calls the model.
