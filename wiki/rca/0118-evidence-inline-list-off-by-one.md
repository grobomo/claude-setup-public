# RCA: An Evidence: line that opened a numbered list kept the list number ...
<!-- Index: RCA: An Evidence: line that opened a numbered list kept the list number ... || #4513 -->

## Symptom
An Evidence: line that opened a numbered list kept the list number as entry 1, so every (evidence N) tag pointed one entry too late

## Timeline
- #1728 added evidence_entries with numbered-list handling for lists on the lines below an Evidence: header.
- #4084 made an (evidence N) tag pick entry N.
- #4513: a reply with `Evidence: 1. path` on the header line gave entry 1 = "1.".

## Cause chain (5 whys)
1. A tag naming entry 2 was judged against the wrong file.
2. evidence_entries kept the token "1." as entry 1, so the first path became entry 2.
3. The list-number rule only covered numbered lines below the header; the header line was split on spaces.
4. Nobody wrote the inline form as a case.

## Why tests missed it
tests/test_check_claims_evidence_tag.sh only used `Evidence: A B` and had no numbered fixture.

## Why nobody noticed sooner (missing alarm?)
The wrong entry mostly shows as a refusal that looks like a bad claim; no alarm tells the two apart.

## Fix
tools/check-claims evidence_entries drops a list number (N. or N)) on an Evidence:/Sources: line and keeps the next token as entry N, without dedupe. The test checks inline, own-line, N) and two entries on one line give the same paths, and tag 2 is judged against the second file; a mutant without the check fails five cases.

## Prevention
- Test each written form of a list, not one (lesson 4513).
