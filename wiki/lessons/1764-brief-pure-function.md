# Lesson: build a prompt as a pure function with the untrusted text fenced (#1764)
Topics: testing security

Make the brief builder data-in, text-out: no hub, clock or file reads. Then table tests pin the section order and the banner fields with no process, and a mutation (swap two sections, drop the fence) is one string edit.

- Wrap every string that came from GitHub, users or logs in one DATA block, and defang the closing marker inside it, or the text can end the block and speak as instructions.
- Truncate by dropping the oldest entries and say how many went, so the model knows the history is cut.
