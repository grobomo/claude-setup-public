# Lesson: a cooldown equal to the timer period skips every other tick (#1077)

The stamp is written seconds after the tick, so the next tick sees "period minus a few seconds" and skips: the real cadence doubles. Give the cooldown slack below the period (here 5 min) and test a stamp just under the period.

**Lesson:** when a timer and a cooldown share a number, check the boundary case (period minus 10 s), not only "0 min" and "over".
