# Lesson: a test server should bind port 0 and publish its port, not guess a random one (#1307)
Topics: workers testing

test_web.sh picked a random port in 20000-40000 and slept 1 s. On a busy CI runner the port was taken ("Address already in use") and the test failed with 10+ FAILs and no hint why (#1287).

Rule: bind to port 0 so the OS picks a free port, write it to a file (write then rename, so it is complete), and make the test wait for that file (up to 5 s) with a clear failure if the server never started.

Check: run the test 20 times, and once with every port in the old range held; no FAIL.
