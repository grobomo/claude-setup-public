# Lesson: give a whole test suite its own long timeout and say the limit when it hits (#1566)
Topics: testing deploy-and-services

A 60 s limit made a healthy 146 s suite look like a failed deploy (#1292). Limits go by what a command is: curl/grep/test 60 s (CHECK_TIMEOUT), a whole test file 300 s (CHECK_TEST_TIMEOUT, as run-after-deploy). The timeout text says "timeout (limit N s), not a test failure" so the alarm is honest.

**Lesson:** when a timeout is reported, print the limit and say it is not a verdict; test with a sleeping fake that passes only under the longer limit.
