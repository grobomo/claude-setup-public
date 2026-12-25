# Lesson: when a timeout constant grows, fixture ages written as bare numbers (40 min) silently fall under it; grep the tests for ages near the old value (#3057)
Topics: testing

Raising MISSING_AFTER from 30 min to 2 h broke two ration tests whose items were 40 min old: no "missing" rows any more. Write fixture ages relative to the constant (or as "past it" with a comment) so the next change does not repeat this.
