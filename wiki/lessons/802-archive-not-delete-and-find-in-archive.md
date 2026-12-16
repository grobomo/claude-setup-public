# Lesson: when a list hides old items by default, every lookup by id must still find them (#802)

Archiving Done cards makes `items()` skip them (GitHub default `archivedStates:[NOT_ARCHIVED]`). The list readers are fine with that, but `move`, `answered` and `adopt` look a card up by number: an old reopened issue would read as "not on the board". The fix is one helper (`Board.find`): look in the live list first (cheap), and only on a miss ask for ARCHIVED too, then restore the card.

Check: grep every caller of the shared fetch and sort them into "lists everything" (want the short read) and "looks up one id" (needs the fallback).
