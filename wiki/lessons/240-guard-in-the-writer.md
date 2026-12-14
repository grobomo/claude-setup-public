# Lesson: put the "keep what the user chose" check in the code that writes, not in the caller (#240)

L2 may only fill an EMPTY Priority field. The check lives in `tools/set-issue-priority`, right before the mutation, so every future caller (triage, a sweep, a script) inherits it, and a caller that forgot it still cannot overwrite a human choice. Check: delete the check, run the tests, and see "already set: kept, no mutation" go red. Gotcha: the triage tests must set `SET_PRIO_BIN` to a fake, or a test run would call the real GitHub.
