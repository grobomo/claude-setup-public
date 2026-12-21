# Lesson: put a switch guard in one function and let every tool call it (#1835)
Topics: board-and-github testing

Both tools/board and tools/doing needed the same "is the switch new, is BREAK_GLASS set, log it" rule. It lives once in `cutover.guard` (and `tools/cutover guard` for shell), so the two cannot drift. Test each caller with a fake gh or fake board that logs calls: "no call logged" proves the skip, "call logged" proves break-glass. Mutate each caller separately.
