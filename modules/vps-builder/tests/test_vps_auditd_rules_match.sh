#!/bin/bash
# shellcheck disable=SC1091
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Role vps_auditd (#4556): its audit rules must equal the hardening watch
# rules file (the role says "same rules as ..."). A rule in one list only
# fails, and the test names it. Env ROLE_TASKS / RULES_IN override the paths
# (used by the mutation checks below).
R=$(cd "$(dirname "$0")/../../.." && pwd)
export ROLE_TASKS=${ROLE_TASKS:-$R/modules/vps-builder/roles/vps_auditd/tasks/main.yml}
export RULES_IN=${RULES_IN:-$R/modules/hardening/logging/50-claude-setup-watch.rules.in}
python3 -I - <<'PY'
import ast, collections, os, re, sys
try:
    import yaml
except ImportError:
    print("SKIP: no python3 yaml module"); sys.exit(0)

PERM = {"write": "w", "attribute_change": "a", "read": "r", "execute": "x"}

def norm(arch, kind, target, perms, sysc, fields, key):
    return (arch, kind, target, "".join(sorted(perms)), ",".join(sorted(sysc)),
            " ".join(sorted(fields)), key)

def from_rules_in(path):
    out = []
    for n, line in enumerate(open(path), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        t = line.split()
        if t[:2] != ["-a", "always,exit"]:
            sys.exit("FAIL: %s:%d: unparsed rule line: %s" % (path, n, line))
        arch = kind = target = key = ""; perms = ""; sysc = []; fields = []
        i = 2
        while i < len(t):
            o, v = t[i], t[i + 1]; i += 2
            if o == "-S": sysc = v.split(",")
            elif o == "-k": key = v
            elif o == "-F":
                k, _, val = v.partition("=")
                if v.startswith(("auid>=", "auid!=")) or k.endswith(("!", ">", "<")):
                    fields.append(v)
                elif k == "arch": arch = val
                elif k in ("path", "dir"): kind, target = k, val
                elif k == "perm": perms = val
                else: fields.append(v)
            else:
                sys.exit("FAIL: %s:%d: unknown option %s" % (path, n, o))
        out.append(norm(arch, kind, target, perms, sysc, fields, key))
    return out

def from_entry(e):
    arches = e["arch"] if isinstance(e["arch"], list) else [e["arch"]]
    kind = "path" if "path" in e else ("dir" if "dir" in e else "")
    sysc = e.get("syscall", [])
    sysc = sysc if isinstance(sysc, list) else [sysc]
    return [norm(a, kind, e.get(kind, ""), [PERM[p] for p in e.get("permission", [])],
                 sysc, e.get("field", []), e["keyname"]) for a in arches]

def from_role(path):
    tasks = yaml.safe_load(open(path))
    v = None
    for task in tasks:
        r = task.get("vars", {}) if isinstance(task, dict) else {}
        if "auditd_rules" in r:
            v = r
    if v is None:
        sys.exit("FAIL: no task with auditd_rules in " + path)
    for name in ("vps_auditd_watch_rules", "vps_auditd_home_rules", "vps_auditd_exec_rules"):
        if name not in v["auditd_rules"] or name not in v:
            sys.exit("FAIL: auditd_rules does not use %s" % name)
    out = []
    for e in v["vps_auditd_watch_rules"] + v["vps_auditd_exec_rules"]:
        out += from_entry(e)
    # home rule: Jinja text holding one dict; the home dir part becomes @HOME@
    txt = v["vps_auditd_home_rules"].replace("'/home/' ~ vps_admin_user ~ '", "'@HOME@")
    m = re.search(r"\[(\{.*?\})\] if", txt)
    if not m:
        sys.exit("FAIL: cannot read the home rule from vps_auditd_home_rules")
    out += from_entry(ast.literal_eval(m.group(1)))
    return out

hard = collections.Counter(from_rules_in(os.environ["RULES_IN"]))
role = collections.Counter(from_role(os.environ["ROLE_TASKS"]))
bad = 0
for label, a, b in (("hardening file only", hard, role), ("vps_auditd role only", role, hard)):
    for r in sorted((a - b).elements()):
        print("FAIL  in %s: %s" % (label, r)); bad += 1
if not hard:
    print("FAIL  no rules parsed"); bad += 1
if bad:
    sys.exit(1)
print("PASS  %d audit rules match in the role and the hardening file" % sum(hard.values()))
PY
