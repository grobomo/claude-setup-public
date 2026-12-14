# Lesson: a test helper that prints only at exit hides every timeout; and the first disk scan on a CI VM is slow (#372)

Sudo-window check 42 (gsu-ask) failed now and then with `out:` empty. The pty driver (`tests/drive-pty.py`) collected all output and printed it at the end; `timeout 150` killed it with SIGTERM, so nothing was printed and the failure looked like "no output at all".

The CI timestamps told the real story: from check 1 to the FAIL was exactly 150 s. In passing runs the same check took about 98 s, and the next grant only 4 s. The grant's audit runs `find / -xdev` for new setuid files. On a fresh GitHub runner (large toolcache, cold disk cache) the first scan takes 80-100 s; later scans hit the cache. Check 42 is the first audit in the "more" part, so it sat close to the limit and sometimes crossed it. The "steps" part showed the same 80 s on its first audit (19c), it just had no timeout around it.

Fix: the driver now prints what it read and exits 124 on SIGTERM, and the test warms the disk cache once after install.

Check: when a test fails with empty output, compare the failure's timestamp with the step's timeout first. Any helper run under `timeout` should flush its output on SIGTERM. When a CI step is slow only the first time, think cold cache.
