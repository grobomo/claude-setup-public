# Lesson: probe the environment before blaming the commit (#1815)
Topics: deploy-and-services testing
<!-- Index: Lesson: probe the environment before blaming the commit (#1815) -->

A test replaced the user manager's private socket; every `systemctl --user` failed for 68 min and deploy-main rejected four good heads, because a failed unit install looked like a bad commit.

- Before a tool blames the input (reject a head), probe the thing it depends on (tools/heal-user-manager --probe). Down: keep the input eligible, alarm, retry.
- Known failure with a known no-sudo fix: repair once (D-Bus Reexecute), verify, stop. Never loop.
- **Gotcha:** `busctl --user` can answer while `systemctl --user` refuses (different sockets), so "bus answers" is the safe-to-repair signal.
- Test with fake systemctl/busctl driven by state files; a mutation per rule.
