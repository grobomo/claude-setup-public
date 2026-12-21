# Lesson: never send a tool's own header to the claim judge (#1853)
Topics: approvals

approve-pr passed "Manager: OK on SHA." plus the REASON to the evidence gate. The judge read the header as a claim ("the manager approved commit X") and no evidence can exist before the approval is posted, so every protected approval was refused (#1728).

**Lesson:** judge only the text a human or model wrote. Facts the tool reads itself (a SHA from gh) are not claims. Post them, do not gate them.

**Lesson:** a gate fix needs two tests: good input passes, bad input is still refused.
