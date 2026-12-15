# Lesson: when several tools write one piece of state, route them all through the one tool that holds the checks (#626)

The task line ("#N phrase") had four writers and readers: tools/doing, the Haiku transcript writer (#545), the PreToolUse gate (#571) and the board's own moves. Only tools/doing checked that #N is an open card and synced the Now column. The writer called the low-level `set_task` directly, so it skipped every later check (#613) and once named a PR in Verify. Fix: the writer now calls tools/doing itself, and a gate checks the joint rule (task card in Now) at every tool call, so a new path that breaks it is caught at once.

Pattern: when a check is added to the front door (tools/doing), grep for every other caller of the function behind it (`set_task`) and route them through the door, or move the check down into the function.

Check: `grep -rn set_task modules tools` lists only tools/doing's helper and hand-off code; the #626 test's R1 section shows the writer refusing a closed or off-Now card.
