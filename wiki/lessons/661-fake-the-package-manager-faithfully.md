# Lesson: a fake package manager must behave like the real one on config files (#661)

My first fake `dnf install` overwrote `/etc/default/earlyoom` every time. Real rpm keeps an edited config file (writes `.rpmnew`) and, on erase, renames a modified one to `.rpmsave`. With the lazy fake, a mutation that removed the "save the original once" guard was NOT caught, because the fake hid the case. Making the fake create the file only when absent made the test catch it.

Also: a new root script run by the approval queue must be added to `wiki/queue/allowlist.txt`, or `tests/test_approval_queue.sh` (case 31) fails.

Check: run the mutation list; every mutant must be CAUGHT.
