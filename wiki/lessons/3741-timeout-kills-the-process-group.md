# Lesson: a subprocess timeout must kill the whole process group, or a hung sh still holds the run (#3741)
Topics: shell-and-scripts testing

write-qa-notes called journalctl, board qa-note and secretary add-local with no timeout, so one hung call held the whole run past the service limit (#1728). subprocess.run(timeout=N) kills only the direct child; a shell wrapper's `sleep` child keeps the stdout pipe open and the run waits anyway. The fix is Popen with start_new_session=True, then os.killpg on timeout (tools/write-qa-notes `call`). The test fakes are `sh` scripts that `sleep 60`, so a plain subprocess.run timeout fails them: the mutation that went back to subprocess.run was caught.

Check: a hung-call test needs a fake that spawns a child, and an outer timeout well under the fake's sleep.
