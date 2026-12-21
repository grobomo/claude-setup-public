# Lesson: when a switch also logs, write the switch first and let the log fall back to a spool (#1799)
Topics: hub testing

tools/cutover renames the switch file into place, then journals through the hub, else appends a spool line. A hub outage must never block a switch-back. **Lesson:** order matters: the safety action first, the audit trail second, with a local fallback. Check: test_hub_down_writes_spool_line.
