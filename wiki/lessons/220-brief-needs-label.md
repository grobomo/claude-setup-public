# Lesson: a brief without the label routes nowhere

**Lesson:** the router only takes cards labelled `worker-ok`. Writing "routing it to a worker" in a comment does nothing. #220 and #281 had full worker briefs but no label, and sat in Queued for days.

Check: when writing a worker brief, add the label in the same step:

    C=OWNER/claude-comms
    L=worker-ok
    gh issue edit N -R $C --add-label $L

Sweep: list Queued cards whose last comment mentions a worker but have no `worker-ok` label.
