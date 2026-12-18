# Lesson: when a step must leave a trace, make the close command refuse without it (#1232)

The review item closed its card with no comment, so the user saw an empty card (#1228). A checklist line asking for notes is easy to skip; a `done` that refuses and prints the one command that posts the notes and closes cannot be skipped. Also queue-then-relay before the close comment, so the notes land first on the card.
