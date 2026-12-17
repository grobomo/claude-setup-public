# Lesson: a counter delta is only a rate once you divide by the time it covers (#941)

The admission gate compared "pswpin pages since the last sample" with a fixed limit of 200. The sample is taken once per router tick, but nothing stored WHEN. After a slow tick, a router restart or a pause, the delta held a long stretch of ordinary swapping, so the gate held starts with gigabytes free. Store the sample time with the counter and divide: pages per minute, with the gap floored at 1 minute so a 1-second gap does not inflate a few pages.

Check: tests/test_route_admission.sh F5 (+400 pages after 1 hour is allowed) fails if the division is removed.
