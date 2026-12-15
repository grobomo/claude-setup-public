# Lesson: build test fakes from a real record, not from the docs (#510)

For the schedule's journal history I picked systemd's "Unit succeeded" message (catalog ID 7ad2d189) as the success mark, wrote a fake journalctl that printed it, and all 47 tests passed. Then I read the same records from my own real user journal: every successful oneshot run showed `ok: null`. Real oneshot runs end with "Finished ..." (ID 39f53479, `JOB_RESULT=done`); the user manager on this server logs no "Unit succeeded" for them. The fake agreed with my reading of the catalog, so it could not catch the error.

Rule: before writing a fake for an external tool, capture one real output (read-only, on this machine) and shape the fake from it. Then run the new parser once on that real output too.

Check: the fake's records match fields seen in a real `journalctl -o json` line, and the parser gives the expected result on real data (here: all real tmpfiles-clean runs ok).
