# Lesson: when a pass skips work for an event that is reported only once, save the event (#3447)
Topics: secretary

The secretary pass skipped L2 triage while the L2 unit was busy and said the refs "are listed again next tick". collect reports a new issue only once, so they were lost. A skip branch must persist what it skips (here $STATE_DIR/l2-refs-pending), and the next free tick must read and clear it. Test: stub collect with one "new issue" line, keep the unit active, then free it and look for the refs in the start call.
