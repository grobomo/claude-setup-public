# Lesson: a failure line should name the cause and the path it checked (#2554)
Topics: testing

A hub "permission denied" after a group add is usually a session that predates the group, not a real fault. Compare the socket dir's group members with os.getgroups() and say "restart user@UID". Likewise print the file path a check used, so a default (HUB_MIRROR unset) is visible. Test such code by swapping grp and os.getgroups in a loaded module, then mutate the check away.
