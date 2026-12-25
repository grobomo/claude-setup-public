# Lesson: when a shadow compares kinds, the new side must say its kind, not have it assumed (#3005)
Topics: testing workers
<!-- Index: Lesson: the shadow drafter names its action kind (#3005) -->

The replies shadow counted every draft as kind reply, so deferred or reacted items always differed. Fix: the drafter prints "ACTION: KIND" first, the tick keeps it with the draft, compare reads it (no kind = reply for old drafts). Only text that would be posted (a reply) goes through the claim check. Gotcha: once the drafter requires the line, every fake claude in older tests must print it too; a missing line is a failure, not a default.
