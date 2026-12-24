# Lesson: a folded timer job must load the EnvironmentFile its old .service had (#2597)
Topics: clock

A systemd `EnvironmentFile=` has no twin in a clock job script: it runs with the clock's bare environment. Source the file in the job (`set -a; . FILE; set +a`) and test it with a stub HOME, so a dropped line fails. Also grep the old unit's own tests (here test_build_today.py) before `git rm`.
