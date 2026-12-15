# Lesson: close a no-reply queue item with defer, not done (#571)

`secretary done ID TEXT` posts TEXT as a comment on the item's issue. I used it to close items that needed no answer (my own note echoed back, a question already answered), and the notes ("no reply needed") went out to the user's cards as noise. `secretary defer ID WHY` closes the item and keeps WHY only in the log.

Check: after `secretary defer`, `gh issue view N --comments` shows no new comment.

Source: `tools/secretary --help` ("done ... REPLY is posted as a comment on its issue"; "defer ID WHY close it without a reply"); session 2026-12-15 07:15 CST, items 1694 and 1699.
