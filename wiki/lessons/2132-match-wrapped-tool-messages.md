# Lesson: match a tool's message with its whitespace folded, because phone-width tools wrap it (#2132)
Topics: testing shell-and-scripts

The daily reflection poster looked for "would hide the open question" in secretary's refusal. Secretary wraps its output at 38 columns, so the live text was "would hide the" newline "open question", and the substring check never matched: the #786 retry never ran (seen live on 2026-12-22, part abb). The old test faked the message on one line, so it passed.

- Match with `" ".join(stderr.split())`, not raw stderr.
- In fakes, copy the real message as printed, line breaks included.
- Put a retry that every call path needs in one helper (`retry_open_ask`), so a new path cannot forget it.
