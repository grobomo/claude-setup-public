# Lesson: journal read access is all or nothing, so copy the one line type you need (#370)

A group (systemd-journal) opens every service's log. To give a user only sshd's "Accepted" lines, a root timer copies those lines to a file with its own group. Use journalctl's cursor (`--after-cursor`), saved after the append: a crash repeats a line, never loses one. Keep the reader's bookmark for the copy file separate from the journal cursor, or a fake cursor breaks journalctl when real access returns.

Check: a test that feeds other message types and extra fields and asserts only 3 fields of Accepted lines come out; then change the filter to accept everything and see the test fail.
