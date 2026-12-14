# Lesson: a worker cannot be woken, so "wake" means start a short run (#437)

The card said "wake the owner worker like wake-idle-claude does for the manager". That script types a line into a tmux session. Workers have no session: each is a one-shot `claude -p` run per card, and no worker prompt ever calls `secretary answers`. So a held `run` item (#430) was never read by a worker; after 30 min it fell back to the manager. Check how the receiver actually runs before copying a push mechanism.

Design: a worker whose run ended (review row, green PR) gets a new short run, `route-start WORKER CARD --wake PR_URL`, when `secretary held WORKER` lists the card. The router starts it in the same tick (under 2 min, the timer period). `held` only reads; `route-start` closes the items with `secretary answers` after it has checked the PR, so a refused PR loses nothing, and puts the text in a fenced DATA block.

Gotchas: (1) a heredoc inside a heredoc: my inner `EOF` ended the outer one and the rest of the edit script ran as shell. Use a different tag (`XEOF`) or write the edit script to a file. (2) A fake in a test must be set for the new command too (`ROUTE_SECRETARY_CMD`), or the test calls the real secretary. (3) Existing tests compared the whole log, so a fake that logs its own calls broke two of them.

Known limit: a run still working when the step ends cannot be woken; its items wait until it ends (then this wake) or 30 min (then the manager).

Check: tests/test_route_cards_to_workers.sh W1-W12, tests/test_route_adapters.sh WK1-WK5, tests/test_secretary.sh H1-H7. Mutations: waking without the held check fails W1 and W6; dropping the 10-min gap fails W4; dropping the age limit in `held` fails H6.
