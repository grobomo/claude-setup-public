# Lesson: prove a whole line in code before the extractor sees it, and reuse the per-claim rule (#4197)
Topics: testing shell-and-scripts

The extractor may list only the TEXT of a says span, so a per-claim check never sees the PATH:LINE or tag and the planner post is refused (RCA 0055, 4.7 h of draft time lost). Fix: prepass() drops a line made only of tagged says spans when every span passes says_ok, the same function the per-claim check calls, so there is one rule. Gotcha: match the whole line (fullmatch); a word after a span or a span with no tag must stay for the model. Check: tests/test_check_claims_prepass.sh, and a run-mutation that disables the branch fails it.
