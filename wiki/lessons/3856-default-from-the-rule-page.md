# Lesson: a gate whose bar is only a flag is not gated by default; put the rule page's numbers in code as the defaults and say in the output where the bar came from (#3856)
Topics: testing

tools/shadow-report took --min-match with no default, so a plain run never checked the 90% / 85% bars of wiki/plans/rebuild-phase-5.md (decision 0206). Now `ledger.RUNBOOK` holds each pair's bar and floor; a flag still wins, and a FAIL reason says "bar from the runbook" or "floor from the runbook" so the reader knows no flag set it.
