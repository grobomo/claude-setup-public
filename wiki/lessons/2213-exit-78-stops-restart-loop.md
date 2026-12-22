# Lesson: a config error should exit 78 and the unit should list 78 in RestartPreventExitStatus (#2213)
Topics: deploy-and-services

A plain `sys.exit("msg")` exits 1, so Restart=on-failure retried a missing token every 5 s (127 restarts in 13 min). Exit 78 (EX_CONFIG) plus `RestartPreventExitStatus=78` in a drop-in leaves one failed unit. Source: man systemd.service, Restart= and RestartPreventExitStatus=. It also overrides Restart=always.
