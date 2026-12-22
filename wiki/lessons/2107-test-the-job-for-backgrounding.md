# Lesson: a job that backgrounds work dies with a oneshot tick (#2107)
Topics: testing

Unit tests run outside systemd, so a detached child survives there and the test passes. Under a Type=oneshot unit the control-group kill removes it. Run jobs in the foreground with their own timeout, and add a test that greps jobs.d for backgrounding. See #2048.
