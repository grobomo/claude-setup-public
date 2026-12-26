# Lesson: a detached unit logs nothing on failure unless it names ExecStopPost (#3281)
Topics: clock

Every launcher that hands work to systemd-run must pass `-p ExecStopPost=.../log-detached-result NAME`, or a failed pass is invisible in the master log. Test it with a fake SYSTEMD_RUN that runs the property with SERVICE_RESULT=exit-code.
