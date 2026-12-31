# Lesson: a guide that says a log line "starts with" TEXT is wrong once the yaml callback prints it (#4609)
Topics: testing deploy-and-services
<!-- Index: Lesson 4609: log lines are not at line start under the yaml callback || grep -F, not ^ -->

With `callback_result_format = yaml` a debug message shows as `msg: TEXT`,
so a `grep '^TEXT'` finds nothing. The guide's 5d now gives Claude
`grep -F` boxes, and a test plays the real role with ansible.cfg and
runs the boxes read from the guide on the log. Run the command the guide
gives, not a prose rule about it.
