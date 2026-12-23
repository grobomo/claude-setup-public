# Lesson: when a read fails, "unchanged" is unproven; cap the wait (#2489)
Topics: router

A back-off that waits while "the Plan comment is the same" must not treat a failed read (None) as "same". Hold it for the floor only, and log the read failure, not the false "same" claim.
