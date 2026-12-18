# Lesson: a card about one host must carry a label that keeps it on that host (#1217)

#1198 said "this host's / is full". A remote worker took it, checked its own disk (15%) and reported "already cleared" while the manager host was at 72%. The worker was right about the wrong machine. Text such as "this server" means nothing to a worker on another host, so the router cannot guess it: the card gets the label `this-host`, and the router starts such a card only on a local worker (log line "#N this-host: local only", why-code K). The filers of health cards (disk monitor, health checks) add the label themselves, and the worker prompt says "the manager host" (a role, never a hostname).

Check: `bash tests/test_route_remote.sh` (cases Q1 to Q5) fails if a remote worker can take a `this-host` card.
