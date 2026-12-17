# Lesson: two entry points to one state need the same rule; put the rule in one helper both call (#990)

#901 taught `board ensure` to add the `manager` label when the manager makes a card, so the opt-out router (#830, #838) leaves it alone. `board adopt` also puts cards in Queued (by hand and from the auto-adopt step, #708), but nobody changed it: `tools/audit-manager-role` found a user question and a gsu plan adopted with no label, routable to a worker. The rule lived inline in `ensure`, so the second door into "Queued card" never got it.

Fix: `manager_labels()` holds the rule; `ensure` and `adopt` both call it. A third entry point only has to call the helper.

Check: when you add a rule about a state (a label, a column, a field), grep for every code path that writes that state (`set_status(.*QUEUED`, `item-add`) and make each call the same helper.
