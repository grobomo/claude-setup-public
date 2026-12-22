# Lesson: systemd-analyze verify exits 0 on a mistyped value, so check its output is empty too (#1918)
Topics: deploy-and-services testing

While checking modules/pain/pain-responder.service.draft, a mutation `Type=simpel` printed `Failed to parse Type=simpel, ignoring` and still exited 0: systemd ignores a bad setting and keeps the default. Only a fatal error (here `ExecStart=python3/x`, not an absolute path) exits 1.

Rule: a unit check must fail on any warning line about the unit, not only on the exit code. tests/test_harness_rca_1792.sh already does this for the hub draft (rc 0 AND no output naming the unit).

Source: command output on AlmaLinux 10 (both mutations, #1918).
