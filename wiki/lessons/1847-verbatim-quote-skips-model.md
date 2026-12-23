# Lesson: when a claim is a literal copy of its evidence, check it with a substring test, not a model (#1847)
Topics: testing security

Context: a weekly note was 12 lines of `- "LINE" (evidence 1)`, each LINE copied from a kept file. tools/check-claims refused four of them with "evidence says no", and a line refused in one try passed in the next. Step 1 paraphrases each claim, so the verdict model judged a paraphrase, not the copied text, and the cached "yes" never hit.

Rule: a deterministic check beats a model whenever one exists. A pure quote (only a 20+ char "..." string, optional tag) that is a substring of the loaded evidence is allowed with no model call; anything wrapped in other words still goes to the model, because the extra words are the claim.

Check: tests/test_check_claims_verbatim.sh uses a verdict stub that always says no: the 12-line note is allowed, a changed number is refused, a sentence wrapping a found quote is refused.
Update #2101: a whole reply line copied from one evidence line (bullet and "(evidence N)" stripped, 20+ chars) also skips the model; never a sub-span, it could drop a "not".
Update #2468: a quote equal to one whole evidence line passes from 10 chars (a part of a line still needs 20).
