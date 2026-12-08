# Plan: root maintenance that runs while Claude is stopped

Status: draft (Claude, 2026-12-07). User on card #5: "Why do you need
me to do this?" Updates (#4), dev tools (#33) and the OpenSCAP scan
(#5) need root AND the ~300 MB Claude uses (451 MB RAM). The user
should only have to open a sudo window (gsu).

## Flow
1. Claude writes the handoff and a sudo plan with one command:
   `$ sudo systemd-run --unit=claude-maint --on-active=90s sh <job>`
   (<job> = a root-owned copy of a reviewed script, e.g. updates +
   install-dev-tools + scan; output to /var/log/claude-maint/).
2. Claude pauses the watchdog (PAUSE file) and ends itself
   (restart-claude-work.sh without the restart).
3. The timer fires once Claude is gone: the job runs with full RAM,
   writes a result file the start hook shows, removes PAUSE, and
   reboots if the kernel changed (reboots are pre-approved).
4. The watchdog starts a fresh Claude, which reads the result and
   the sudo-window audit (the job ran from the planned command).
Safety: the job copy is root-owned (Claude cannot change it after the
grant); PAUSE expires after 60 min anyway; the job logs every step.
