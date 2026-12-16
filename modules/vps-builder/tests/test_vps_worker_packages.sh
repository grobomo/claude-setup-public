#!/bin/sh
# Static check (no container, no root): the worker package list
# has what the worker tools need (#624). tar: tools/run-mutation.
D=$(cd "$(dirname "$0")/.." && pwd)/roles/vps_remote_workers/defaults/main.yml
fail=0
line=$(grep '^vps_worker_packages:' "$D")
for p in git tmux acl tar; do
  if echo "$line" | grep -qE "[[,] *$p *[],]"; then echo "PASS  $p listed"
  else echo "FAIL  $p missing from vps_worker_packages"; fail=1; fi
done
# EPEL list: ShellCheck, as on the builder (#880)
if grep '^vps_worker_epel_packages:' "$D" | grep -qE '[[,] *ShellCheck *[],]'
then echo "PASS  ShellCheck in vps_worker_epel_packages"
else echo "FAIL  ShellCheck missing from vps_worker_epel_packages"; fail=1; fi
exit $fail
