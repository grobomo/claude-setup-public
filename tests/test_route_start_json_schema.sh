#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Hermetic. #4519: run_script() in tools/route-start must put
# --json-schema with the HANDOFF_SCHEMA JSON in the claude command.
cd "$(dirname "$0")/.." || exit 1
python3 -I - <<'PY'
import importlib.machinery as m, importlib.util as u, json, shlex, sys
sys.path.insert(0, "modules/runner")
l = m.SourceFileLoader("route_start", "tools/route-start")
s = u.spec_from_loader("route_start", l)
r = u.module_from_spec(s)
l.exec_module(r)
cmd = r.run_script("", "")
w = shlex.split(cmd)
ok = "--json-schema" in w and \
    json.loads(w[w.index("--json-schema") + 1]) == r.HANDOFF_SCHEMA
print("PASS  claude gets --json-schema HANDOFF_SCHEMA" if ok
      else "FAIL  no --json-schema with the schema")
sys.exit(0 if ok else 1)
PY
