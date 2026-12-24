# Lesson: when the receiver stamps the real clock, fake time by moving only the checker's "now" forward (#2806)
Topics: testing

deadman-record writes `at = time.time()` for a beat, with no clock override. An end-to-end test cannot fake that time, so it runs the real beat and record and gives deadman-check `--at real_now + N min`. The effect is the same as "N minutes passed" without changing a module.

Gotcha: a mutation (STALE = 0) only fails the test if the test has a ping that STALE judges. So record main's own tick ping fresh (1 min old) before each check: then STALE = 0 adds an extra alert and the test fails.
