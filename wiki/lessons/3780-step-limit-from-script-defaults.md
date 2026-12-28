# Lesson: derive a gsu step's time limit from the waits of the scripts it runs, and lint it (#3780)
Topics: workers testing

The 3382 queue run had no '# limit' line, so its login step got the 10 min gsu default while the wrapper waits up to 600 s per user for two users. A limit typed by hand drifts when LOGIN_WAIT_S or the user list changes; tests/test_queue_login_step_limit.sh reads both from the scripts and fails any steps file whose limit is below users*wait+120 s.
