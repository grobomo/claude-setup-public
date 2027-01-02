# Lesson: when two tools both move the same field from different inputs, make the mover read the other's source, or they fight (#4762)
Topics: board-and-github workers

The one-Now rule (tools/board) moved cards by task lines; the router stopped runs whose card left Now. A review route has no task line, so the board moved its card out and the router killed the fix run it had just started. Fix: the board also reads routes.db, and the router re-asserts Now for a fix run instead of stopping it. Check for this pattern when a state field has more than one writer: list every writer and the input each one trusts.
