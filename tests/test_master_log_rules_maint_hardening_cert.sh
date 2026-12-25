#!/bin/bash
# Rules files for maintenance, hardening, cloud-cert (#2996).
cd "$(dirname "$0")/.." || exit 1
python3 -I - <<'P' || exit 1
import sys
sys.path.insert(0, "modules/pain")
import master_log_rules as M
want = {
 "maintenance": {"maintenance.failed": 2},
 "hardening": {"hardening.ssh-changed": 1,
               "hardening.selinux-changed": 1},
 "cloud-cert": {"cert.check-failed": 2, "cert.expiring": 2},
}
bad = 0
for part, kinds in want.items():
    rules = M.load_rules(part)
    for k, lvl in kinds.items():
        r = M.rule_for(rules, k)
        got = r["level"] if r else None
        if got != lvl:
            print("FAIL %s %s: want %s got %s" % (part, k, lvl, got))
            bad += 1
sys.exit(1 if bad else 0)
P
echo "ok: rules files load, levels match"
