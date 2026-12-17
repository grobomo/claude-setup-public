# Lesson: write a state mark to a tmp file and os.replace it, never open(path, "w") (#1049)

open(path, "w") truncates the file before the write. When the disk filled, the Stop hook's worker-flags-seen mark was left empty, so the hook treated it as "no mark" and showed five already-handled flags a second time. Writing to path + ".tmp", flushing, then os.replace keeps the old mark whole if the write fails, and the tmp is removed. keep-working-on-stop.py now has one helper, write_mark, used by all its mark writers (idle flag, restart asks, flags-seen, review/doing asks, stop-repeat); it logs and returns False instead of raising.

Check: grep keep-working-on-stop.py for `"w"`: only write_mark may open for writing. Test 26 in tests/test_work_hooks.sh makes the state dir read-only and checks the old mark is intact.
