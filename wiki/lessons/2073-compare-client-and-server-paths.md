# Lesson: when two files must agree on a path, a test reads both and compares them (#2073)
Topics: testing deploy-and-services
<!-- Index: Lesson: a test must compare a client's socket path with the server's (#2073) -->

clock.service named /run/hub/hub.sock while the hub unit listened on /run/claude-hub/hub.sock. The clock draft was written before the hub unit, each file looked right alone, and every tick failed for a day. tests/test_hub_socket_paths.py now reads every unit and draft under modules/ that names a hub socket and compares it with the hub unit (%t as /run, %S as /var/lib). A scan that finds too few references fails too, so a changed pattern cannot make it pass by seeing nothing.
