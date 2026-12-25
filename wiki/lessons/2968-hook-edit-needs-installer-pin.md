# Lesson: editing a pinned hook file also needs its PIN in the installer (#2968)
Topics: agent-firewall

The installer pins the sha256 of each hook source, so any edit to firewall-pretooluse.py fails test_firewall_hook.sh until PIN_HOOK is updated (`install-managed-hooks.sh --print-pins`). Change both in one PR.
