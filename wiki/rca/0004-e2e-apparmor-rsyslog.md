# 0004: log e2e fails only on the CI runner
<!-- Index: RCA 0004: log e2e fails only on the CI runner -->

Found: 2026-12-10 CST, by CI (test-modules,
log-forwarding-e2e, both matrix legs).

## Symptom
In the e2e test, rsyslogd on the receiver container cannot
read its CA cert, cert or key ("could not be accessed:
Permission denied"), then fails to apply capabilities
(capng_apply=-4) and exits. Every role run that restarts
rsyslog fails. The same image, packages and file modes run
clean in a local rootless podman container.

## Timeline
- Earlier runs failed at other steps (RCA 0002), so the
  rsyslog start was never reached.
- 2026-12-10: diag() output in CI showed the denial.

## Cause chain (5 whys)
1. Why can't root read a 0644 file? Not file modes: a
   mandatory access control (MAC) layer denies it.
2. Which layer? Containers have no SELinux here; the Ubuntu
   host runs AppArmor (a MAC system that limits programs by
   path).
3. Why does a host profile touch a container? Privileged
   containers do not get docker's own profile, and Ubuntu's
   `usr.sbin.rsyslogd` profile attaches by executable path,
   which matches inside the container too.
4. Why is /etc/pki/tls denied? The Ubuntu profile allows
   Debian paths (/etc/ssl), not RHEL paths.
5. Why not seen locally? This server runs SELinux, not
   AppArmor.

Status: confirmed by CI run 48694001588 (2026-12-10):
with the profile unloaded, rsyslog starts and lines arrive
(check 7 passes on both legs). The only denials left are
for systemd-detect-virt, which the test does not need.

## Why tests missed it
Local runs use a different host MAC system.

## Fix
test-modules.yml: before the e2e test, unload the host
rsyslogd profile (throwaway runner only). diag() now also
prints host AppArmor denials.

## Follow-up: what the first green start exposed
- Check 8 (cert from another CA) passed even in the anon
  mutant. bad1 trusted the other CA too, so the SENDER
  refused log1; the receiver was never asked. Fix: bad1
  now trusts the fleet CA but keeps its other-CA cert
  (check 5b), so only the receiver can refuse it.
- Check 6 failed because a parallel `dnf install` failed
  silently on one container. Fix: retry once with output
  shown, then stop with a clear error.

## Prevention
- Done: diag prints host denials, so a MAC block shows up
  directly in the log.
- Done: lesson "privileged containers still meet host MAC".
- Follow-up (CI 48696467181): new check 5b used
  `cmp`, which the minimal image lacks (diffutils).
  Now compares sha256sum (coreutils). Checks 8-11
  passed in that run, so the CA swap itself works.

## Sources
- [Launchpad 2009230](https://launchpad.net/bugs/2009230)
- [Ubuntu bug list post](https://lists.snapcraft.io/archives/foundations-bugs/2025-May/538095.html)
- [Red Hat BZ 2216919](https://bugzilla.redhat.com/show_bug.cgi?id=2216919)
