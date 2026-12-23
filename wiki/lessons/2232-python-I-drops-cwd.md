# Lesson: `python3 -I -m unittest NAME` cannot import a test module from the current directory; use `discover -s . -p FILE` (#2232)
Topics: testing

`-I` (isolated mode) leaves the current directory out of `sys.path`, so `python3 -I -m unittest test_webpush` fails with `_FailedTest` import errors even when run inside the test folder. `unittest discover -s DIR` adds DIR to the path itself, so it works under `-I`. Source: https://docs.python.org/3/using/cmdline.html#cmdoption-I and the first run of tests/test_deadman_webpush_container.sh (#2232).

Also: a podman `-v SRC:DST:z` relabels the host folder for SELinux; for a read-only test mount use `--security-opt label=disable` instead, so the host clone is left as it was.
