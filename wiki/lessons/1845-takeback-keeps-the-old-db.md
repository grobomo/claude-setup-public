# Lesson: when a takeover replaces a database, rename the old one and record what you need from it first (#1845)
Topics: shell-and-scripts testing

`modules/restore/takeback` puts the VPS copy in place of the main host's hub database. The old one is renamed to `DB.pre-takeback` (with its `-wal` and `-shm`), never deleted or overwritten.

- Read what the compare step needs (the old last event id) and save it in `takeback.state` BEFORE the rename. A kill between the two steps then loses nothing.
- Re-run rule for "target exists": old name taken and the live name is the new copy -> go on; the live name is something else -> stop and touch neither. Never pick a new name and overwrite.
- Make each step safe to repeat and write it to a state file after it is done. Test it by killing between steps (edit the state back) and comparing the end state with a clean run.
- Test that the freeze really happens by logging the fake stop commands, then mutate the freeze out and see the test fail.
