# hardening/openscap

Check a server against a security benchmark (default: CIS Server Level 1) with OpenSCAP,
using the scanner and rules your distro ships. **Scan only: changes no settings.**

`scan-cis-compliance.sh [PROFILE]`:
- installs `openscap-scanner` and `scap-security-guide` from the distro repo if missing
  (asks first);
- checks memory (300 MB RAM + swap), runs the scan, prints pass/fail counts;
- saves `results.xml`, `scan.log` and `failed-rules.txt` in
  `/var/lib/claude-setup/openscap/<time>/`.

`sh scan-cis-compliance.sh list` shows the other profiles (CIS Level 2, ANSSI, ...).

Supported: RHEL family with dnf (content file `ssg-<id><major>-ds.xml`). Tested in CI on
AlmaLinux 10. Why this content and not a GitHub hardening script: decision 0009.

## Parts
- `scan-cis-compliance.sh`: installs the scanner if missing, runs the benchmark scan and saves the results.
- `tests/`: test of the scan script.

## First-time steps

Close Claude first on small servers. Then:
```
cd ~/claude-setup/modules
cd hardening/openscap
sh scan-cis-compliance.sh
```
Copy `failed-rules.txt` to Claude. The HTML report is optional (`REPORT=1`): on some
systems oscap fails to build it ("growing nodeset hit limit") and it uses much more memory. Fixes are chosen
one by one and applied by other modules (for example `hardening/selinux`).

## Known limit: memory (2026-12-06)

In CI (AlmaLinux 10 container) the full CIS Level 1 scan peaked at about 5.8 GB, and with the
reference server's limits (450 MB RAM + 512 MB swap) it was killed after 6 minutes (exit
137). So the full scan does not fit a 451 MB server yet. Next: find which rules use the
memory (scan rule by rule) and scan the rest; see the project board (card #5).
