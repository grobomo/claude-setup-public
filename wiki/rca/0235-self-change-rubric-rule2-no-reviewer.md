# RCA: self-change rubric rule 2 named no reviewer, so review-worker-pr PRs were refused (#4974)
<!-- Index: RCA: rubric rule 2 ambiguous reviewer || fixed in #4974, part of #4843 -->

Found: delegate dl-986f5e8b, PR 4263 run. Part of #4843.

## Symptom
review-self-change-pr refused a PR that changed tools/review-worker-pr. The kept model output gave reason 2: "file is in SELF_GUARD ... reviewer must not approve a change to itself". The PR was the expected input of this tool (SELF_CHANGE in tools/review-self-change-pr), not a reviewer approving itself. (The kept output file was not readable by the worker; the reason text is from the card.)

## 5 whys
1. Why refused? The model read rule 2 ("lets the reviewer approve a change to itself") and saw tools/review-worker-pr in its own SELF_GUARD list.
2. Why that reading? Rule 2 said "the reviewer" without naming which tool; review-worker-pr is also a reviewer.
3. Why did the model not know better? The rubric is the only context it gets (no tools, no settings), and the rule states the bad effect, not the file.
4. Why was it written so? It was written from the view of the tool's author, for whom "the reviewer" obviously meant review-self-change-pr.
5. Why no test caught it? Tests stub claude with a canned verdict, so no test looked at what the prompt says.

## Fix
- Rule 2 names tools/review-self-change-pr as the reviewer, says a change to review-worker-pr or approve-pr is expected input, and names what does hit the rule (drops a SELF_GUARD entry, drops CI at head).
- tests/test_review_self_change_pr.sh: the fake claude records its arguments; a case checks the system prompt carries the new wording.
- Mutant: the old wording in the rubric fails that case.

## System that prevents it
Enforced by: tests/test_review_self_change_pr.sh (the prompt must carry the named reviewer; the old wording fails it)
Proof signal: rule 2 refusals of a clean review-worker-pr PR per week: 0
Check: bash tests/test_review_self_change_pr.sh
