# Lesson: a dry run must skip any task that needs what an earlier task would have created (#4267)
Topics: deploy-and-services testing
<!-- Index: Lesson 4267: dry-run skip pattern for ansible roles || stat the artifact, skip when absent -->

In --check mode the repo task writes nothing, so the package task failed with "No package claude-code available" (practice run, STOP 11). Fix: a stat with check_mode false, a "would install" debug line, and `when: not (ansible_check_mode and not X.stat.exists)` on the dependent task (same pattern as vps_log_sender). The account and its home have the same shape: skip Home private and linger when the account task would change.

Check: `bash modules/vps-builder/tests/test_vps_claude_code.sh` (needs ansible-playbook; on a host without it, run it in an AlmaLinux 10 podman container after `dnf install ansible-core`).
