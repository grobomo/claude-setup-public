# Lesson: a hardened system unit with no User= runs as root and cannot write $HOME paths, so point every write at its StateDirectory (#2003)
Topics: deploy-and-services

The pain responder draft had `ProtectSystem=strict` but no `User=`. It ran as root, and its spool default (`~/.local/state/pain`) fell under `/root`, which strict mode makes read-only. `systemd-analyze verify` passed: it checks syntax, not where the code writes. When writing a unit, list every path the code writes (grep for `expanduser`, `XDG_`, env defaults) and set each to a dir under `%S/NAME` with an `Environment=` line. Source: systemd.exec(5) (ProtectSystem, DynamicUser), modules/pain/spool.py.
