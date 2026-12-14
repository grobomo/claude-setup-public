# Lesson: find where CI time goes from gaps between log lines, not from guesses (#407)

The card guessed container setup or dnf install made sudo-window slow. The step timings (GitHub API `actions/runs/RUN/jobs`) said setup took about 5 s; all the time was inside one test step. Gaps of 8 s or more between timestamped log lines (`gh run view RUN --log --job JOB`) then showed it: a cold walk of / for setuid files took 79-186 s per job, about 40% of the job, while the test's real one-minute waits were only 65-130 s. The fix (empty tmpfs over big unused runner toolchains) targets that walk only.

Check: before optimizing a CI job, list the log-line gaps over a few seconds and name the top three. If the plan does not touch one of them, it is a guess.
