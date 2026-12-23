# Lesson: approve-pr writes the "Manager: OK on HEAD" header itself, so the reason starts with the evidence (#1728)
Topics: board-and-github workers

Approving PR 2070, the manager's reason file began with "Manager: OK on 854b90e8.", the way a hand-written review used to start. `tools/approve-pr` refused it twice: first "no evidence entry", then, with "(evidence 1)" added, "evidence says no".

Why: `tools/approve-pr` builds the header itself (`body = f"Manager: OK on {head[:12]}."`) and runs the claim gate only on the reason (`claim_gate.require(over or reason, ...)`, #1853). The header in the reason is then a manager sentence like any other, and no kept file says "Manager: OK". Deleting the line passed on the next try, and the posted review still started with the header. The tool side of this is [never send a tool's own header to the claim judge](1853-judge-own-header.md); this lesson is the caller side.

Check: a reason file for `tools/approve-pr` starts with the quote bullets; `head -1 FILE` must not print "Manager: OK". Send-back files are different: they keep "Manager: changes on HEAD." as line 1, because `secretary say` adds no header.
