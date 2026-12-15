# Lesson: an unreadable config is not "off" (#649)

A status check that parses a tool's output must tell "the setting is absent" from "I could not read it". As a normal user `grubby --info=DEFAULT` prints Permission denied and no args line, so a naive "psi=1 not in args" says `off`, and a later `enable` would act on a lie. Treat "no args line" as `unknown` and refuse to change anything from it.

Check: a fake tool that exits 1 must give `unknown`, and `enable` must refuse (tests in `modules/system/maintenance/tests/test_enable_kernel_psi.sh`).
