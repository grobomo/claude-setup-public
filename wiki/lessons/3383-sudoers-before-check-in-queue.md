# Lesson: a gsu-file into /etc/sudoers.d needs no extra step, and a "mutation" check must prove the order test would fail (#3383)
Topics: approval-queue

approval-queue already runs visudo -cf before installing under /etc/sudoers.d/ (file-prefix 0440), so a sudoers file is just one gsu-file line placed before the step that needs it. Gotcha: my first order-mutation helper got a wrong path, grep failed, and the check passed vacuously; read a test's stderr, not only its last line.
