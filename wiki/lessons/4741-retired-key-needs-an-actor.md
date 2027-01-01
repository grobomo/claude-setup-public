# Lesson: a retired key needs an actor (a card), and an alarm must not expire by age (#4741)
Topics: workers testing

The RETIRED-KEY alarm dropped rows after 48 h, so five keys with no card vanished from it (RCA 0176). An alarm that expires by age hides unowned work; it should hold until the thing it names has an owner. The filer now files a card per retired non-user key and skips twins of an already carded key.

Check: tests/runner/test_p0_step_retired_cards.py and tests/test_worker_alarm_retired_keys.sh.
