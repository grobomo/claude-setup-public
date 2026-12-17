# Lesson: a refusal that means "already done" is a no-op, not a failure (#965)

queue-ask treated every secretary refusal as an error, so an ask the user had already answered raised a P3 alert. Match the specific "already asked and answered" text and exit 0; keep every other refusal fatal. Test both the match and the non-match.
