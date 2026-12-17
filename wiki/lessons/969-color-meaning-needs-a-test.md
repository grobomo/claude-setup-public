# Lesson: a color rule ("red = danger") needs a hue test, not a code review (#969)

Findings said "the manager banner is red", but the manager is purple: the red was claude2's worker color, and orange and pink also sat within 40 degrees of the Stop all red. Look up which token really draws the thing before fixing it. The check now computes hue from the CSS hex values and fails if any worker color is near a danger red; mutants prove it (WC10, WC11).

Check: `python3 -I modules/comms-app/tests/check-worker-colors.py` exits 0.
