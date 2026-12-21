# Lesson: a poster listed "exempt" must really post with the exempt voice (#1823)
Topics: testing workers

The gate (#1607) exempts only `secretary say --as router|service`. Three tools were listed "exempt" in tests/claim-gate-posters.txt but called `secretary say` with no voice, so their fixed text was refused for a day (queue-ask, digest). The list test only checked that a note existed. **Lesson:** a list that says what a file does needs a test that reads the file's call lines (tests/test_machine_posters_voice.sh). Also keep the full output of a failing job in a file and name it in the log line: a last-line log hid the refused text.
