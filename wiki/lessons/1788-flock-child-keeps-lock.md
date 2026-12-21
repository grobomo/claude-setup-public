# Lesson: killing `flock FILE CMD` does not free the lock while CMD lives, so a test that holds a lock should hold it in its own process (#1788)
Topics: testing

`flock -n repair.lock sleep 60` forks `sleep` with the locked file open. `Popen.kill()` kills only `flock`; `sleep` keeps the open file and the lock (flock(2): the lock belongs to the open file description, shared by forked children). The watchdog-lock scenario then saw "busy" long after the fake run "ended".

How to apply: in a test, take the lock with `fcntl.flock(open(path, "a"), LOCK_EX | LOCK_NB)` in the driver and `close()` it to end the fake run. In real units, the process that must hold the lock is the one that runs for the whole job (the repair run, step 5).

Source: flock(2) https://man7.org/linux/man-pages/man2/flock.2.html
