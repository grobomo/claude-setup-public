# Lesson: a role that needs per-server or secret input must skip itself when that input is empty, and never handle a credential (#1254)

The monitoring role installs the heartbeat sender, which needs a GitHub repo, an issue number and a logged-in `gh`. The role skips unless repo, issue and user are all set, asserts their shape before they reach a root-owned unit file, and leaves `gh auth login` to a person. One shared issue between servers would make them overwrite each other, so each server gets its own.
Check: `sh modules/vps-builder/tests/test_vps_monitoring_static.sh` (no ansible needed); the container test adds apply, rerun changed=0 and drift repair.
