# Lesson: when a step can drop items for several reasons, name every reason in the alert, not only the first one handled (#2660)
Topics: router

The split already named twin refusals (#2447) but overlap skips still showed as "split found nothing", so the manager could not tell a busy file from an empty plan. Collect each drop reason in its own list and print them all in the head. Also: cut a title at the last space, never mid-word, so the suffix keeps one space.
