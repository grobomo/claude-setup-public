# Lesson: when the card says "every run does X", make X the default, not a flag nobody passes (#4421)
Topics: security testing

PR #3965 put remote hosts behind `--hosts` and no caller passed it, so the card's "every host" never happened. Make the asked behaviour the default and give the opt-out a flag (`--local`). Then test the default with no flags, and break it on purpose to see the test fail.
