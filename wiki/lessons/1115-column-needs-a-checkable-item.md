# Lesson: a "pending" column must name something a script can check, or the app shows an approval with nothing to approve (#1115)

- Seen: #249 and #68 sat in "Pending approval" with no steps file, no waiting run and no ask, so the app showed "Needs approval" with nothing to tap.
- Fix: the hourly sweep looks for a steps file on main, a waiting run naming the card, or an open approval ask; none twice, 15 min apart, moves the card to Queued.
- Rule: a failed read (GitHub down) must never count as "nothing pending"; the sweep moves nothing then.
