# Lesson: a card the router files for a P0 card must copy its p0-of-N label (#1952)
Topics: router

While a P0 runs only p0-of-N cards start, so an unlabelled child of a P0 card never starts. Any code that files a card from a parent card: copy the parent's p0-of-* labels, and keep the card if the lookup fails.
