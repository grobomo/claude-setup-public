# 0187: The pain-inputs group goes in sysusers.d, not tmpfiles.d (#2331)
<!-- Index: 0187 Pain inputs group via sysusers.d; root installer pinned by 2309.steps || accepted, supersedes the draft lines of 0186 -->
Topics: deploy-and-services workers

Status: accepted, 2026-12-22. Part of #1728. Supersedes only the draft conf lines of 0186; the rest of 0186 stands.

## Context
The draft of 0186 put `g pain-inputs - -` in /etc/tmpfiles.d/pain-inputs.conf. systemd-tmpfiles refuses it ("Path pain-inputs not absolute", exit 65): tmpfiles.d(5) has no `g` type, and every line takes an absolute path as field 2. Groups are declared in sysusers.d(5).

## Options
1. groupadd in a script. Works, but is not declarative and is not re-applied by the boot units.
2. /etc/sysusers.d/pain-inputs.conf with `g pain-inputs -`, plus /etc/tmpfiles.d/pain-inputs.conf with only the two `d` lines. Chosen.

## Choice
- /etc/sysusers.d/pain-inputs.conf: `g pain-inputs -` (system group, id picked by systemd-sysusers).
- /etc/tmpfiles.d/pain-inputs.conf (USER = main user), two lines: `d /run/pain-inputs 2750 USER pain-inputs -` and `d /run/pain-inputs/outbox 2750 USER pain-inputs -`.

- Installed by modules/pain/install-pain-inputs-dirs.sh USER, pinned and run as root through wiki/queue/2309.steps. It runs systemd-sysusers, then systemd-tmpfiles --create, on its own file only, and fails unless both dirs show USER:pain-inputs 2750.

## Why
Each file type does one job, as the man pages define it (sysusers.d(5), tmpfiles.d(5)). Order matters: the group must exist before tmpfiles can chown to it; at boot systemd-sysusers.service runs before systemd-tmpfiles-setup.service, so both files keep working after a reboot.

## Cost
Two conf files instead of one. The installer is a root step (gsu).
