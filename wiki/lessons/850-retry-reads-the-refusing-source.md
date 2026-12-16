# Lesson: a retry must read the same source the refusing check reads, not a downstream copy (#850)

The daily reflection post is refused when the open ask is missing. The retry looked at gh, a downstream copy that can lag or come back empty, so it posted nothing and the service showed a failed alert. The ask lives in the secretary outbox, which is the source the refusal reads. Reading it first fixed the retry.

Check: for any retry or fallback, name the source the refusing check reads and make the retry read that same one. A test should return "nothing" from the downstream copy and the item from the source.
