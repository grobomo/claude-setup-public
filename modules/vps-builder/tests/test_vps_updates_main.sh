#!/bin/bash
# shellcheck disable=SC1091
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_updates main tasks (#1199): dnf-plugins-core is installed before
# the update, the update is all packages ("*") at state latest, and the
# reboot check (reboot.yml) is the last task. Env ROLE_TASKS overrides the
# path (mutation checks). Skips without the python yaml module.
R=$(cd "$(dirname "$0")/../../.." && pwd)
export ROLE_TASKS=${ROLE_TASKS:-$R/modules/vps-builder/roles/vps_updates/tasks/main.yml}
python3 -I - <<'PY'
import os, sys
try:
    import yaml
except ImportError:
    print("SKIP: no python3 yaml module"); sys.exit(0)
t = yaml.safe_load(open(os.environ["ROLE_TASKS"]))
fail = 0
def ck(name, ok):
    global fail
    print(("PASS  " if ok else "FAIL  ") + name); fail += (not ok)
def dnf(i):
    return t[i].get("ansible.builtin.dnf", {}) if i < len(t) else {}
ck("1 three tasks", len(t) == 3)
ck("2 first: dnf-plugins-core present", dnf(0).get("name") == "dnf-plugins-core" and dnf(0).get("state") == "present")
ck("3 second: all packages, state latest", dnf(1).get("name") == "*" and dnf(1).get("state") == "latest")
inc = t[-1].get("ansible.builtin.include_tasks") if t else None
ck("4 last: reboot.yml included", inc == "reboot.yml")
sys.exit(1 if fail else 0)
PY
