# Lesson: when no hook sees an event, detect it lazily from state you already own (#961)

The UX walk is "done" when its card closes, but nothing runs at that moment. Instead the tool stores the commit when it files the card (`ux-walk-pending`). The next run that finds no open card knows the card was closed and promotes pending to `ux-walk-last`. No webhook, no extra timer.

Gotcha: a first run with no state must not count all history as "changed". The deploy check seeds the state with HEAD and files nothing; only the weekly path files without state.

Check: `bash tests/test_file_ux_walk_card.sh` ("card closed: pending promoted").
