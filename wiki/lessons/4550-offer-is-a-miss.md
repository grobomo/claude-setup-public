# Lesson: a reply that ends in an offer is a send not made (#4550)
Topics: comms-app

A prompt rule is not enough: check the reply text and re-ask once. Reuse the existing re-ask path (#4240) instead of adding a second one. Re-ask only when no ROUTE was sent, so a request is never sent twice.
