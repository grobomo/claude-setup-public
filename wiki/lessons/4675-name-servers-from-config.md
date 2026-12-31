# Lesson: name a server by a short label read from untracked config, with a generic default, never "this server" (#4675)
Topics: monitoring comms-app

A reader on a phone cannot tell which machine "this server" or "second server" means once there are two. A label such as vps1 says it in four letters. The real name stays out of the code (rule 8): SERVER_LABEL or ~/.config/claude-setup/server-label, default vps1; remote rows use their host-stats file label in lower case (VPS2 -> vps2). Test: tests/test_server_labels.sh.
