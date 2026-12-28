# Lesson: a text check finds the rule it bans in its own "never do X" notes; reword them instead of allow-listing (#3716)
Topics: wiki-and-docs testing

The check for "15 min tick" text (tools/check-pacing-text) hit 17 files. Ten were notes that said "never on a 15 min tick" (decision 0247). Allow-listing them would hide a real hit added later in the same file, since the allow file works per path. Rewording them to "the slow clock lane" left only files whose hits name a job's own schedule or a test's fake clock.
