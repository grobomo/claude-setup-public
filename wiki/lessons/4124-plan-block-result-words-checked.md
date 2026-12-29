# Lesson: an exemption for a block must not hide the whole block; keep the parts that can still be a claim (#4124)
Topics: testing general

#4084 dropped a whole Plan: block before the result-word check. A result sentence in the same paragraph ("Plan: x. The bug is fixed.") then went unchecked, and no test fed one. Now the block is split into sentences: a result word stays checked unless a modal (will, must, when, if, after...) is within two words; Done when/Test/Acceptance lines, quoted text and digit counts stay hidden.

**Lesson:** when you exempt a region from a check, test the exemption's edge with a claim inside the region, not only a claim next to it.
**Lesson:** a modal near a result word is a heuristic. Each result word is judged alone ("Fixed it after the rebase, all tests pass": "fixed" is guarded by "after", "pass" is not, so it is refused).
