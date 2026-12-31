# Lesson: a "never twice" check must read every place the thing is named (#4514)
Topics: workers testing

The user-key filer read titles only, so a card naming the key in its body got a twin. Fix: one targeted search per candidate, not a bigger bulk read. Check: tests/runner/test_p0_step_user_key_card.py fails if the body check is removed.
