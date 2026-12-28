# Lesson: when a state change follows an event you own, do it at the event, keep the timer as backup (#1442)
Topics: board-and-github workers

A sweep that needs 2 sightings 15 min apart on an hourly timer left a card in "Needs decision" for up to 2 h after the manager had answered it. The secretary already knows the moment: its relay just posted the reply. So the relay now calls the sweep's own check for that one card (`sweep-needs-you.py --card N`). The sweep keeps its 2-sighting rule for asks that arrive late, and runs every 15 min (every clock tick; was hourly).

- Reuse the rule, not a copy: the new entry point is a thin function over `waiting_no_ask`.
- Fail safe: a failed read or a reply with an ask marker moves nothing.
- Gotcha: a test that fakes the board (BOARD_CMD set) must not reach the real sweep, so the hook runs only with SWEEP_CMD or an unset BOARD_CMD.
