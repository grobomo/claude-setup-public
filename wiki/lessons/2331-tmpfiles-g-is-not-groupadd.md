# Lesson: tmpfiles.d has no `g` line, it cannot create a group; groups go in sysusers.d (#2331)
Topics: deploy-and-services

Decision 0186 drafted `g pain-inputs - -` in a tmpfiles.d file; systemd-tmpfiles refused it with "Path pain-inputs not absolute" (exit 65). tmpfiles.d(5) lists no `g` type and wants an absolute path in field 2 of every line (types here: d D e v q Q x X r R z Z t T h H, from the man page); sysusers.d(5) has its own `g NAME ID` line that creates a group.

- Rule: a new system group = one sysusers.d line, then dirs owned by it = tmpfiles.d `d` lines. Run systemd-sysusers before systemd-tmpfiles (boot does the same).
- Check: `systemd-tmpfiles --dry-run --create FILE` (or a stub test) before a draft line goes into a decision record.
