# Lesson: a capped slot must be released in finally, and retries share one log row (#3372)
Topics: comms-app

Acquire a slot non-blocking (429 when full) and release it in `finally`, so failures never leak it. Retry inside the slot and log once, so a retry does not spend the daily cap. Test parallel caps with a slow stub and a threads test, then mutate the cap to 1.
