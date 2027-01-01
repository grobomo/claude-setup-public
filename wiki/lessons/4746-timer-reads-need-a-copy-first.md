# Lesson: a timer that reads the same data as its neighbours must read the shared copy first (#4746)
Topics: board-and-github

Twelve callers each ran `board cards-json` and two timers ran `board sync-now` every tick; the 30 s copy age was shorter than the tick, so every read was cold and GraphQL ran dry (RCA 0177). Rule: a periodic reader takes the shared copy when it is a few minutes old (tools/cards-json-cached) and a periodic writer runs only when its inputs changed (sync_now_gate.py). Test: run the reader twice and assert zero gh calls the second time.
