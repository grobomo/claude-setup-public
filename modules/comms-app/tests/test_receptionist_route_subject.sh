#!/usr/bin/env bash
# dl-5239a56c (#1728, #4504): the receptionist prompt routes by the
# request's subject; the parser still accepts any ROUTE line.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$D" <<'P'
import ast, sys
d = sys.argv[1]
src = open(d + "/serve-comms-app.py", encoding="utf-8").read()
tree = ast.parse(src)
prompt = next(ast.literal_eval(n.value) for n in tree.body
              if isinstance(n, ast.Assign)
              and getattr(n.targets[0], "id", "") == "RECEPTION_PROMPT")
fail = 0
for want in ("not one it only mentions",
             "never to a card named only as an example",
             "why is claude5 on #151 -> a router card",
             "the summarize button on #3568 is hidden -> ROUTE: #3568"):
    ok = want in prompt
    fail += not ok
    print(("ok  " if ok else "FAIL") + " prompt has: " + want)
sys.path.insert(0, d)
import route_tags
tags = route_tags.ROUTE.findall("Sent.\nROUTE: #151 why claude5\n")
ok = tags == ["#151 why claude5"]
fail += not ok
print(("ok  " if ok else "FAIL") + " parser keeps ROUTE: #151", tags)
sys.exit(1 if fail else 0)
P
