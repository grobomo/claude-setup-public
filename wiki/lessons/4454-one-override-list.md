# Lesson: two hidden overrides beside the named one defeat the rule; keep one list and make the board a view (#4454)
Topics: workers

The user said only a named assignment may override the P0, yet borrow (0254) and spare-assign overflow (0261) quietly let unassigned workers start other cards. When a rule has a single allowed exception, grep for every other path that returns True in the same check (here Router.may) and retire it. Build the status board as a read-only view of the same files the router reads, so it cannot disagree with the router; test the board rule and the router rule against the same cases.
