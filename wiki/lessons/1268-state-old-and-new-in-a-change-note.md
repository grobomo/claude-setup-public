# Lesson: a change note names old value, new value and the reason (#1268)

Topics: board-and-github workers

When a bot changes a field, comment "OLD -> NEW because WHY" so a human can see and undo it. Check the code path first: L2 only fills an empty field, so OLD is always "none"; do not invent "P3 -> P2" when no old value exists.
