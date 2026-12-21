# Lesson: a scenario that ships real backups is proven by feeding the receiver a bad one (#1831)
Topics: testing

A scenario that runs the real receiver and restore script needs no mock for "wrong file" or "truncated copy": the receiver refuses them (SHA and size check), and the driver treats a refusal as failure. So the mutation is one edit to the driver (ship reversed or half the bytes) and `tools/run-mutation` shows CAUGHT. Put time budgets (the 60 min restore) in setup.json as numbers, so a third mutation is a config edit.
