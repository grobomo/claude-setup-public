# Lesson: "unreadable = finding" needs an opt-out for things the user could never read, or the guard alarms forever (#1030)

The security guard fails closed: any entry it cannot read is a finding (#258). Phase 1b added root-only boundaries (`/etc/firewalld` is root 750, `/etc/wireguard` root 700; polkit refused `firewall-cmd --list-all-zones` for the worker account). Read as a normal user, those entries would fail on every 15-minute run, the unit would stay red, and a red that never clears teaches everyone to ignore it.

Fix: an `if_readable` flag that compares states, not just the current read. Unreadable at baseline and now: nothing to compare, no finding (the baseline prints a warning, so it is a known gap, not a silent one). Readable then, unreadable now: finding. Unreadable then, readable now: drift. Fail-closed still holds for every change; only the "never could read it" state is quiet.

- Second catch: `gh api -i` prints headers then the body. A filter that scans every line for a header name can be fooled by the body; stop at the first blank line. A mutation (remove the stop) showed no test covered it until a body with a fake header was added.

Check: `bash modules/monitoring/security-guard/tests/test_check_security_drift.sh` tests 38 and 41-44.
