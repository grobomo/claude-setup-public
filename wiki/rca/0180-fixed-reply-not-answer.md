# RCA: Send-back answered by a Fixed reply or body edit sat unseen: PR 407...
<!-- Index: RCA: Send-back answered by a Fixed reply or body edit sat unseen: PR 407... || #4754 -->

## Symptom
Send-back answered by a Fixed reply or body edit sat unseen: PR 4073 13 h, PR 4153 4 h

## Timeline
A worker answered a send-back with a PR body edit and a "Fixed:" reply (or CI went green by a main merge). No new code commit. PR 4073 waited 13 h and PR 4153 4 h in "sent back, no push".

## Cause chain (5 whys)
1. No new review ran. 2. The router saw the send-back as unanswered. 3. ask_reads (tools/route-prs) took the newest commit with fewer than 2 parents as the answer time (#1541, so a branch-updater merge cannot hide a send-back). 4. Every later commit was a main merge, so none answered. 5. The only answer path was a code commit; a Fixed reply was ignored (asks() skips it).

## Why tests missed it
Tests covered commit dates and fix runs (#3040, #3062), never a reply-only answer.

## Why nobody noticed sooner (missing alarm?)
The old PR alarm looks at age and CI, not at the sent_back flag, so a PR stuck in sent_back looked like a PR waiting on its worker.

## Fix
#4754: in ask_reads, a "Fixed" comment by the PR owner after the send-back answers it. The router then queues an auto-review at the head, so a false Fixed is caught. A merge alone with no reply still does not answer (#1541). A body edit alone is not read: REST and gh list give no body-edit time; the Fixed reply is the signal.

## Prevention
tests/test_route_prs_fixed_reply_answers.sh: owner reply answers, merge-only does not, stranger reply does not; mutation-checked.
