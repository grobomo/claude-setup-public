# Lesson: show plain labels for log words, keep the raw word in the log, and test the map against the code (#1011)

The Activity page printed raw audit words ("feedread", "unreact") and the Stats table used short codes ("gsu", "acts"). The fix keeps the raw word in the log file (old lines and greps still work) and maps it to plain words only when the page is drawn. A unit test reads every literal `self.audit("...")` word from the source and fails if one has no label, so a new action cannot ship unlabelled. Prefix words ("prio P2", "wake NAME") need a prefix table.

Check: run modules/comms-app/tests/test_plain_words.py.
