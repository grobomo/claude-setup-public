# Lesson: an alarm key must not contain anything that changes while the problem lasts (#1368)

Topics: watchdog, alarms, scorecard

The scorecard counts one alarm per new watchdog key. A card list or count inside the key (START FAILS cards, ALL IDLE count) made every change a new alarm and reset the streak. Strip such parts in `norm()` and add a test that changes them between runs.
