# Lesson: check whether a unit is a user unit before asking for root to reload it (#1635)
Topics: ops
The card asked for a gsu step to reload and restart the comms-app unit. That unit lives in ~/.config/systemd/user, and tools/deploy-main already copies changed installed user units, runs systemctl --user daemon-reload and restarts the services. A root step would have been wasted approval time. Only /etc/default/earlyoom needed root. Also: `approval-queue steps` does not check gsu-file hashes. `approval-queue plan` does, so test a steps file with plan.
