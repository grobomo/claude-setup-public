# Lesson: before folding a job, grep whether another timer already runs it (#2621)
Topics: clock systemd

run-security-guard was marked "fold" but login-alerts.timer had run its check since #1948; only dead unit files and an open inventory row were left. The card said so: check first, then just delete and mark retire. The guard still alerts if the clock stops, because login-alerts.timer is its own systemd timer, not a clock job.
