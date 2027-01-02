# Lesson: a proof signal is only proof if a job runs it (#4882)
Topics: workers testing

RCA 0206's signal ("self-change PRs waiting over 2 h: 0") failed 30 min after its fix merged and nothing noticed: the lint only checked that the line had a number. A prevention fix is done when a command measures its signal on a clock and alerts once on a miss, not when the page says a number.

Check: tools/check-rca-proof runs every `Check:` line of wiki/rca pages 0193 on; tests/test_rca_proof.sh pins one alert per failing RCA.
