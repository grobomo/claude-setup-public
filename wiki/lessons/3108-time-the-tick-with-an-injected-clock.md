# Lesson: time a tick with an injectable monotonic clock so slow-path tests need no sleep (#3108)
Topics: testing deploy-and-services

A fast lane only holds if every tick stays short, so run_due prints "tick N took S s" and posts a clock-slow-tick pain over CLOCK_SLOW_TICK_SEC. The clock is a parameter (default time.monotonic), so a test passes a fake that returns 100 then 230 instead of waiting 130 s.

Check: python3 -I tests/clock/test_fast_tick_duration.py
