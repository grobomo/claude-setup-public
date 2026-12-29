<!-- Index: RCA 0051: needs-input ask cut mid-word -->
# RCA 0051: the needs-input ask lost its last words (#4104)

## Symptom
The ask on #559 for #1970 read "...the repo path on the VPS, th" and dropped "then the deadman GitHub token". The user did not know to have the token ready. The TEXT is 87 chars.

## Cause chain
1. needs_input_of() returned m.group(1)[:60], a hard cut.
2. The cut dated from #3485, when the ask only named the card. #3770 started quoting the TEXT but kept the cut.
3. input_lines() already wraps at 38 columns, so the cut was never needed for width.
4. The #3770 test used a TEXT under 60 chars (test 6 used 62, with no check on the end), so it could not see a cut.

## Fix
Return the whole TEXT. Test 13 uses an 87-char TEXT: the last word is in the ask and every line fits 38 columns. Mutation: restoring [:60] fails test 13.

## Why it got through
A test of a truncation needs input past the limit and a check on the END of the output, not only its width.
