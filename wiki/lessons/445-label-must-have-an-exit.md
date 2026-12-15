# Lesson: a state label needs an exit rule, and a check that enforces it (#445)

The `blocked` label was set by `board block` but nothing ever removed it, and the router's card pool never looked at it. So blocked cards that were finished-waiting stayed labelled for good, and the label also stopped nothing. Fix: the router skips blocked cards, and tools/unblock-cards lifts the label when every #N / PR N in the newest "Blocked:" comment is closed or merged (any failed lookup keeps it blocked: fail closed).

Also: a test stub that logs into the shared "nothing happened" log breaks every dry-run check. Give a new stub its own log file.

Check: bash tests/test_unblock_cards.sh; change `reversed(comments)` to `comments` and U6 fails.
