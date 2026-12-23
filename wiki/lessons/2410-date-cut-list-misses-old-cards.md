# Lesson: a list cut by date cannot say an old card is closed; read a missing card on its own (#2410)
Topics: testing deploy-and-services

write-qa-notes fetches issues with `created:>=DAY`, the oldest due watch. The gate card for watchdog.timer (#1970) is older than that, so "missing from the list = closed" (the card's plan) would have kept the false finding forever. Fix: look in the list first, and read only a missing gate card with one `gh api` call (cached per run); an unreadable card still counts as closed, so the safe side is a finding.

Check: a test whose gate card is absent from the fake list but open via the api gets no finding.
