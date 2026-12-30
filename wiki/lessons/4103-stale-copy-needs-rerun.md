# Lesson: an alert-only copy check leaves the copy stale until a human acts; let deploy-main re-run the installer (#4103)
Topics: deploy-and-services
An installer that renders a repo template into ~/.claude was re-run only when the installer file changed (#1886), not when the template changed. So #4093 edited SKILL.md.in and the hourly check failed forever. **Lesson:** give every copy installer both markers (installed-copies and deploy-rerun) so deploy-main self-heals when --check-copies fails.
