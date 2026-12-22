# Lesson: in a test, wait for the tool's own signal, not a fixed sleep (#2064)
Topics: testing
<!-- Index: Lesson 2064 wait for an event, not a sleep || flaky stop-all test -->

A background `(sleep 0.5; rm ...) &` races the tool's start-up time; on a busy runner start-up took longer, so the event fired before the tool looked. Wait until the status file shows the state you need, then act. Also: a big import done "just in case" is load-sensitive; skip it when its feature is off.
