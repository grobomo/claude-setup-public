# Lesson: a tool that overwrites a one-slot setting must save the old value, or --clear loses it (#4154)
Topics: router
<!-- Index: Lesson 4154: pin keeps what it replaces || pin-worker saves the replaced pin; --clear restores it (RCA 0057 option A) -->

A one-off re-pin overwrote the user's long-lived pin and `--clear` deleted the file, so 7 hours passed with no pin (RCA 0057, #3498). Now a pin over a different card saves the old one in STATE_DIR/PIN-SAVED (outside PIN/, which the router reads), and `--clear` restores it. Rule: any "set" on a one-slot value keeps the old value, and "undo" restores it.
