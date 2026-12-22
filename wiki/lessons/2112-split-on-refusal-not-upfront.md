# Lesson: split a long post only when the gate says so, and log each posted part, so quiet days stay one comment and re-runs never double-post (#2112)
Topics: testing general

The claim gate counts claims with a model, so the poster cannot know the count ahead. post-daily-reflection.py first tries the whole comment; on "split the reply" it halves the part (sections, then paragraphs) and retries each half. Each posted part key goes in parts-posted; a re-run skips those and goes straight to the halves of a part that was already started. The done mark (posted) is written only when every part is in.

A test with a timestamped path in the output and a check like `"9" not in tail` is flaky: check only the line you mean.
