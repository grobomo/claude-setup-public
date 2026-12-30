# Lesson: a leave-nothing check needs one snapshot tool with stubs for each source, not ad-hoc find (#4291)
Topics: testing

tools/snapshot-host-state snaps users, groups, units, packages, /etc hashes and HOME; each source has a SNAP_* knob so tests need no root. A mutation that drops the /etc part must fail the test (it does). A full /etc hash pass with a per-file sha256sum took about 10 s on this host.
