# Lesson: add the hold label before the card reaches the column the router reads (#838)

With opt-out routing (#830) every Queued card goes to a worker unless it has the `manager` label. The secretary adopts a new user issue into Queued. If it labeled the card after `board adopt`, a router tick in between could hand a question to a worker. So the secretary labels first, then adopts.

**Lesson:** when a label means "do not touch", set it before the step that makes the item visible to the consumer, never after. Same for every reader of the gate: the router, the manager's task-line guard (`board is-open --manager`) and the audit must use one rule, or one of them disagrees about whose card it is.

Check: `tests/test_secretary.sh` ML2 (label line before the adopt line in one shared call log).
