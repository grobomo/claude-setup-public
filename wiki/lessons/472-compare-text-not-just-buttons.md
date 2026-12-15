# Lesson: a dedupe check must compare what makes two things the same, not a shared label (#472)

The #420 re-ask check keyed on the button set only, so generic buttons ("merge|problem") on two unrelated questions were refused. Fix: also compare the normalized question text (strip marker, sender tag, links, numbers; fuzzy ratio >= 0.8). Gotcha: the stored body had a "[L4 claude]" tag the new text lacked, which dropped the ratio below 0.8 and broke the old test; normalize both sides the same way.

Check: tests/test_secretary_say.sh T1 (same buttons, different text, allowed) fails if the text check is removed.
