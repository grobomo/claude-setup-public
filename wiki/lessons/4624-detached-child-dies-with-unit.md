# Lesson: start_new_session does not save a child from systemd; give it its own unit (#4624)
Topics: workers testing

A child started with Popen(start_new_session=True) inside a systemd unit still sits in the unit's cgroup. When the unit ends, KillMode=control-group kills it. Tests that run outside systemd never show this: the child lives. #4488's card filer wrote an empty log for days because of it.

Rule: work that must outlive a pass runs as its own transient unit (systemd-run --user --no-block --collect, RuntimeMaxSec), launched by a clock job. Every fail-open path writes one dated log line, so an empty log means "never ran", not "nothing to do".

Check: tests/test_clock_job_p0_file_cards.sh and tests/test_route_start_p0_step.sh cases 24-27.
