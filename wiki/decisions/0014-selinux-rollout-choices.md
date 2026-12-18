# 0014 SELinux rollout choices
<!-- Index: 0014 SELinux rollout choices -->

Date: 2026-12-06. Status: accepted (decided by Claude; the user delegated: "consider
yourself in charge of deciding the best approach"). Plan: `wiki/plans/selinux.md`.

1. **Updates first, own reboot; SELinux later, separate reboot.** If something breaks we
   know which change did it.
2. **Permissive before enforcing.** Permissive only logs, so step 1 cannot lock anyone out.
   Enforcing is switched on live first (`setenforce 1`, undone at once by `setenforce 0`)
   with an SSH session kept open, then made permanent.
3. **Install `policycoreutils-python-utils`** (distro `appstream` package, 3.11, which needs the pending updates first: installed policycoreutils is 3.10;
   `semanage`, `audit2why`) to read and fix denials properly. Fixes are labels and
   booleans, never blind `audit2allow` rules.
4. Web console access is unknown; the design above does not depend on it. The user should
   still check it exists before the enforcing step.
