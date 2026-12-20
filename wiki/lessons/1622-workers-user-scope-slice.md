# Lesson: workers run as user scopes, so their memory cap is a user slice, not a system slice (#1622)
Topics: deploy-and-services
<!-- Index: Lesson 1622: worker memory cap is a user slice || route-start --slice -->

`tools/route-start` starts each worker with `systemd-run --user --scope`, and `sudo -u` does not leave the cgroup. So worker processes live in the manager's user manager, and a system `Slice=` in a worker unit has no effect. The cap is a user unit `claude-workers.slice` (no root; user@.service delegates memory) plus `--slice=` on the scope. Source: systemd.resource-control(5), systemd.slice(5).
