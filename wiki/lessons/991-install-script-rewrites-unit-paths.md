# Lesson: an install script should rewrite the checkout path in units, and skip reload when nothing changed (#991)

- Shipped units hard-code one checkout path; the installer rewrites it to its own directory, so any clone works.
- Compare file content before writing; reload only on change. That makes a second run a real no-op, and a test can prove it with a logging fake `systemctl`.
- Keep the rollback (`--uninstall`) free of the STOP-ALL guard: a stop switch must never block undoing.
