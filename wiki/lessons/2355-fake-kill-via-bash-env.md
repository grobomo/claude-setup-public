# Lesson: to test a race with a process ending, fake kill with BASH_ENV instead of timing real sleeps (#2355)
Topics: testing shell-and-scripts

A loop that sleeps and then acts must check its condition again after the sleep: the world (here, the watched run) can change during it. A test for that race with real `sleep` processes is flaky. Instead, point `BASH_ENV` at a file that defines a `kill()` function with a call counter: a non-interactive bash script loads it before running, so the function replaces the builtin and the run "ends" at exactly the Nth check. See tests/test_silent_watch.sh.

Also: cutting a time like `1700000000.9` at the dot (`${t%.*}`) loses up to a second; keep the full value and compare with awk.
