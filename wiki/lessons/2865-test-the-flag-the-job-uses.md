# Lesson: a test must grep for what the job really passes (#2865)
Topics: testing

Test 29 looked for `-E "PATH=$PATH"` but the job passes `--setenv=PATH`, so it tested a flag that was gone. Grep for the current flag, and mutate the job (drop the line) to see the test fail.
