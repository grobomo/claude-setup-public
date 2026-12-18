# Lesson: a failure note must carry its own evidence (#1301)

"ended without a PR" said nothing about why, so 10 failures in 24 h could not be grouped without digging in router state. The note now adds rc, minutes run, CARD.out size and the last line of the last message (cleaned: no links, mentions, backticks). Pattern: when code records a failure, put the 3-4 facts that tell causes apart into the same line, so the card is the diagnosis. Gotcha: the last message is worker-shaped text, so it goes through clean() before it reaches a card.

Topics: workers
