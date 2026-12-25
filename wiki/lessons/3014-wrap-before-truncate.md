# Lesson: truncate outside text first, then wrap it, so the closing tag survives (#3014)
Topics: security
Cutting a wrapped string at a size limit can chop the closing tag. Cut the raw text, then wrap. Keep dedupe keys built from the raw text so wrapping (random id) never changes them.
