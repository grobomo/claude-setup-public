# Lesson: a completeness test must read what runs, not a list the author keeps (#4420)
Topics: testing workers

The org chart test took units and jobs from files but part names from a list typed in the test, so the receptionist was missing and nothing failed. Rule: take the names from a source of truth (roster, process list) and add a live sensor that lists what runs and is not in the page. A systemctl --user call in a clock job needs XDG_RUNTIME_DIR (set it to /run/user/UID if unset). A claude process started by systemd-run --scope is outside its unit's cgroup: check its parent processes too.
