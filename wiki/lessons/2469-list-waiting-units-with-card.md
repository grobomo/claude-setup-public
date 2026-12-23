# Lesson: a unit absent on purpose goes in a list with its card, and the list expires when the card closes (#2469)
Topics: deploy-and-services testing

A watcher that flags "not installed" cannot tell a mistake from a unit that waits on a card. Keep a file (`not-installed-units.txt`: UNIT CARD REASON) and treat the unit as ok only while CARD is open. Once CARD closes, flag it, so the list cannot rot.

**Lesson:** when the card state cannot be read, keep the old flag. A noisy alert is safer than a hidden one.

Mutation: skipping the list check made the "listed + open -> ok" test fail.
