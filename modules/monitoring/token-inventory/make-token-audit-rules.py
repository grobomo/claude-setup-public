#!/usr/bin/env python3
"""make-token-audit-rules.py: audit rules for the token files (#99).

Reads the token inventory (same file and parser as
check-token-inventory.py) and prints audit rules, one pair per `cred`
row that has a path:
  reads by anyone but the owner -> key tokenread
  writes/attribute changes      -> key tokenwrite
The owner reads its tokens on every call, so owner reads are not
logged. Install the output as /etc/audit/rules.d/55-claude-token-reads.rules
(root; see wiki/plans/token-read-audit.md). Syntax: auditctl(8).

Usage: make-token-audit-rules.py > FILE
Env: TOKEN_INVENTORY (inventory path), HOME.
Exit: 0 ok, 1 a path is unsafe (space, quote, not absolute) or no rows.
"""
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "cti", os.path.join(HERE, "check-token-inventory.py"))
cti = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cti)

SAFE = re.compile(r"/[\w./@+-]+")


def rules(rows, uid):
    out, bad = [], []
    for r in rows:
        if r["kind"] != "cred" or r["path"] in ("", "-"):
            continue
        p = cti.expand(r["path"])
        if not SAFE.fullmatch(p):
            bad.append(r["path"])
            continue
        out.append(f"-a always,exit -F arch=b64 -F path={p} -F perm=r "
                   f"-F uid!={uid} -k tokenread")
        out.append(f"-a always,exit -F arch=b64 -F path={p} -F perm=wa "
                   f"-k tokenwrite")
    return out, bad


def main():
    out, bad = rules(cti.read_inventory(cti.INV), os.getuid())
    for b in bad:
        print(f"make-token-audit-rules: unsafe path refused: {b}", file=sys.stderr)
    if bad or not out:
        if not out:
            print("make-token-audit-rules: no cred paths", file=sys.stderr)
        return 1
    print("## 55-claude-token-reads.rules (made by make-token-audit-rules.py)")
    print("## Search: ausearch -k tokenread -i")
    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
