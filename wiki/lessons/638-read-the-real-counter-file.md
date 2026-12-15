# Lesson: before building a check on a kernel file, read that file on the real server; the spec's file may count the wrong thing or be switched off (#638)

The card said: watch PSI (`/proc/pressure/memory`) and each worker slice's `memory.events.local` for oom_kill. Two minutes of `cat` on the reference server changed the design:
- `/proc/pressure/memory` does not exist. The kernel has PSI built in but off by default (`CONFIG_PSI_DEFAULT_DISABLED=y` in `/boot/config-*`; turn on with the boot flag `psi=1`, https://docs.kernel.org/accounting/psi.html). A check that alerts only on PSI would watch nothing here, so OOM counting must work without it.
- A worker slice that had a real OOM kill shows `oom_kill 0` in `memory.events.local` and `oom_kill 1` in `memory.events`. The kill is counted in the cgroup of the killed process (a scope below the slice); `.local` is "not hierarchical" (https://docs.kernel.org/admin-guide/cgroup-v2.html). Reading `.local` would have missed every kill.

Tests with fixture files cannot find either problem: fixtures copy the spec, not the machine.

Rule: for each file a check reads, `cat` it on the real target once, ideally where a known event happened, and compare with what the spec expects.

Check:

```
cat /proc/pressure/memory
S=/sys/fs/cgroup/user.slice
grep oom_kill $S/user-*/memory.events
K=/boot/config-$(uname -r)
grep CONFIG_PSI $K
```
