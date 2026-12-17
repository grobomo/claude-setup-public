# Lesson: a setting changed for one read goes in a try/finally helper, so a failed read cannot leak it into later checks (#1056)

take-screenshots.py checked "reduce motion" inline twice: `emulate_media(reduced_motion="reduce")`, one `evaluate`, then `emulate_media("no-preference")`. If the evaluate raised, the page stayed in reduced motion and every later animation check on it read "none" and passed. Moving the pair into `lib/look.py` `under_reduced_motion()` (shared with the UX walker) put the restore in a `finally` at no extra cost. A mutation that drops the `finally` fails the stub-page test.

Check: grep for a set/read/unset triple written inline (media, env, locale, a route); make it one helper with `finally`, and test it with a read that raises.
