# Lesson: a deliberate pin on a card outranks the blocked hold on its PRs (#3795)
Topics: board-and-github testing

The blocked label held every PR of a card, even one the user pinned a worker to with tools/pin-worker (#3384): the worker could never ship it. card_blocked.pinned_to(card) now reads STATE_DIR/PIN; a pinned card is not refused and not listed. Fail closed stays: no pin, a pin on another card, a junk or unreadable PIN file all keep the hold.

**Lesson:** when two controls disagree (a hold vs. a deliberate pin), say which wins in one function and test every way the override file can be wrong.
