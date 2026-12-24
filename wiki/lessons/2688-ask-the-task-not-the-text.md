# Lesson: to find what an old hub case is about, follow its task id to the task payload, never parse the case text (#2688)
Topics: comms-app testing

A deadline-late case carries a task_id; the reply task's payload holds the item id. Reading GET /tasks/ID is exact; the case text ("Deadline d7 passed its due time. reply to item 12") is a display string that may change. Also: a status column can say more than a derived "kind" -- the ledger maps a merged item to "no action", but the item is still closed, so its deadline must end.
