# Lesson: a test that sets the env override skips the conf line it should test (#4144)
Topics: testing

The maintenance runner read USER= (gsu human) instead of PLANUSER= (Claude), and both old tests set MAINT_USER, which bypasses that line. Add one test that runs with no override and a fake conf where the two keys differ (USER=a, PLANUSER=b), then mutate the key name to prove it fails. See RCA 0063.
