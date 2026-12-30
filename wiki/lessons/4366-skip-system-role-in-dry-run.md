# Lesson: a dry run cannot install a package, so guard the system role that needs it (#4366)
Topics: deploy-and-services

A rhel-system-role (firewall, auditd) assumes its package is installed; in --check mode on a fresh VPS the package is absent and the role stops (STOP 8 and 9 of the practice run). Stat the daemon binary with check_mode false, print a would-install line, and skip the include_role only when check mode and the binary is absent. A real run always includes the role. Test with a stub collection that prints a marker, so a dropped `when` shows as a marker in the output.
