# Lesson: a folded timer whose unit file sits in another test or installer list must be dropped from each list (#1890)
Topics: monitoring

Folding a timer touches four places: checks.conf, the new check script (git add it), the installer (stop installing, disable on upgrade) and every test that listed the unit (path audit, install test). A third party that reads the old timer (wake-idle-claude.sh asks if office-watchdog.timer is enabled) keeps working only if told: list it for the manager.
