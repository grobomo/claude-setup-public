# Lesson: put a service secret in a root env file outside its ConfigurationDirectory (#2212)
Topics: deploy-and-services

For a DynamicUser unit, systemd may chown its ConfigurationDirectory= to the dynamic uid, so a secret there is no longer root-controlled. Keep it in a root-owned 0600 file elsewhere; PID 1 reads EnvironmentFile= as root, and the file overrides Environment= (man systemd.exec). Add it with a drop-in written by the installer, not an edit of a hash-pinned unit. Gotcha: a missing token makes the client exit and restart-loop; it never reaches the hub, so there is no 401.
