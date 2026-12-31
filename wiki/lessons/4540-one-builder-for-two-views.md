# Lesson: when a second view needs the same widget, extract the builder, do not copy it (#4540)
Topics: comms-app

The main page drew status blocks inline in the status poll. For the details view the body became `cblock(b,d,T)`, called by both. Passing `T` (can the user act) as a parameter that shadows the global kept every old string test valid and made the copy read-only. Gotcha: a status block is idle (no task) when its card is not a Now card, so a test must hold a card that is Now on the board. Selectors like `document.querySelector(".cb[...]")` must be scoped to the main page once a second copy exists.
