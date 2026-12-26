# Lesson: when a cutover turns the old runner off, check who now makes each task (#3302)
Topics: phase5 clock

Under replies new, the secretary skipped comment items, the shadow tick ran only in shadow and ingest was not running: nobody made the reply task. List each producer and the switch word it works under before a cutover. Reuse the same idempotency key (reply-ID) so shadow and new never double a task.
