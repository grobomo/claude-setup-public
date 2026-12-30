# Lesson: when a literal must stay a literal, pin the copy to one source with a test (#4176)
Topics: testing

<!-- Index: Pin a literal copy to its source with a test || #4176 -->

RECEPTION_PROMPT is read with ast.literal_eval, so it cannot reference ask_rules.QUOTE_RULE. The rule text lives in QUOTE_RULE and the prompt holds a copy. A test fails if they differ. A test that greps substrings does not prove two copies agree. Rebuild the value from the source and compare it.
