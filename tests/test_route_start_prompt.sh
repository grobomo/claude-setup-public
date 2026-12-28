#!/usr/bin/env bash
# Worker prompt asks for a "How to test" PR
# section (#451: the router posts it).
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
P=tools/route-start
if grep -qF '"## How to test" section' "$P"
then ok "prompt asks for How to test"
else no "prompt lacks How to test"; fi
if grep -qF 'Tap ok if it works, problem if not.' "$P"
then ok "prompt gives the ok|problem line"
else no "prompt lacks the ok|problem line"; fi
if grep -qF 'tools/next-wiki-number wiki/rca' "$P"
then ok "prompt names next-wiki-number"
else no "prompt lacks next-wiki-number"; fi
if grep -qF "FLAG: can't do: WHY" "$P"
then ok "no-plan prompt tells the worker how to hand back (#830)"
else no "prompt lacks the can't-do flag"; fi
if grep -qF 'tools/grade-worker-pr --fix-stat BODYFILE' "$P"
then ok "prompt runs --fix-stat before preflight (#926)"
else no "prompt lacks --fix-stat"; fi
if grep -qF 'run tools/push-and-open-pr BRANCH TITLE BODYFILE' "$P" \
  && grep -qF 'Push by running tools/push-and-open-pr' "$P" \
  && ! grep -qF 'run_in_background: true' "$P"
then ok "worker and fix prompts use push-and-open-pr (#3752)"
else no "prompts lack push-and-open-pr or keep background push"; fi
# #3773: every brief line that runs push-and-open-pr also waits
if ! grep -F 'tools/push-and-open-pr BRANCH' "$P" | grep -vqF -- '--wait STATUSFILE' \
  && ! grep -F 'push-and-open-pr' "$P" | grep -qF 'then end your turn'
then ok "push briefs name --wait, none ends the turn (#3773)"
else no "a push brief lacks --wait or says end your turn"; fi
if grep -qF 'secrets, deploy, a decision) goes under ## Needs the manager' "$P"
then ok "prompt names the manager heading (#1961)"
else no "prompt lacks the manager heading"; fi
# #1217: a this-host card says "manager host" (a role, never a hostname)
out=$(python3 -I - <<'PYEOF'
import importlib.machinery as m, importlib.util as u, sys
sys.path.insert(0, "tools")
l = m.SourceFileLoader("rs", "tools/route-start"); mod = u.module_from_spec(u.spec_from_loader("rs", l)); l.exec_module(mod)
a = mod.build_prompt("claude6", 5, {"title": "t", "body": "b", "labels": [{"name": "this-host"}]}, None)
b = mod.build_prompt("claude6", 5, {"title": "t", "body": "b", "labels": [{"name": "worker-ok"}]}, None)
print("host" if "the manager host" in a else "nohost", "host" if "the manager host" in b else "nohost")
PYEOF
)
if [ "$out" = "host nohost" ]
then ok "this-host card prompt names the manager host; a plain card does not (#1217)"
else no "this-host prompt note wrong: $out"; fi
# #1410: worker and fix-run prompts forbid ending a run on a background wait
out=$(python3 -I - <<'PYEOF'
import importlib.machinery as m, importlib.util as u, sys
sys.path.insert(0, "tools")
l = m.SourceFileLoader("rs", "tools/route-start"); mod = u.module_from_spec(u.spec_from_loader("rs", l)); l.exec_module(mod)
k = "Never end a run waiting (#1410)"
a = mod.build_prompt("claude6", 5, {"title": "t", "body": "b", "labels": []}, None)
b = mod.FIX_RULES.format(worker="w", n=1, pr=2, branch="b", why="x")
print(("yes" if k in a else "no"), ("yes" if k in b else "no"))
PYEOF
)
if [ "$out" = "yes yes" ]
then ok "worker and fix-run prompts carry the never-wait rule (#1410)"
else no "never-wait rule missing from a prompt: $out"; fi
out=$(python3 -I - <<'PYEOF'
import importlib.machinery as m, importlib.util as u, sys
sys.path.insert(0, "tools")
l = m.SourceFileLoader("rs", "tools/route-start"); mod = u.module_from_spec(u.spec_from_loader("rs", l)); l.exec_module(mod)
b = mod.FIX_RULES.format(worker="w", n=1, pr=2, branch="b", why="x")
print("yes" if "--fix-stat" in b else "no")
PYEOF
)
if [ "$out" = "yes" ]
then ok "fix-run prompt tells the worker to refresh the stat after a rebase (#1536)"
else no "fix-run prompt lacks --fix-stat after rebase: $out"; fi
# #1544: wip ref line: resumed branch only, only if the branch lacks it
out=$(python3 -I - <<'PYEOF'
import importlib.machinery as m, importlib.util as u, sys
sys.path.insert(0, "tools")
l = m.SourceFileLoader("rs", "tools/route-start"); mod = u.module_from_spec(u.spec_from_loader("rs", l)); l.exec_module(mod)
mod.config = lambda k: "o/r"
B = "claude6/5-x"
def fake(status, exists=True):
    def g(*a):
        if "matching-refs" in a[1]: return ("refs/heads/wip/" + B + "\n") if exists else ""
        return status + "\n"
    return g
r = []
mod.gh = fake("ahead");    r.append(mod.saved_wip("claude6", "5", B))
mod.gh = fake("ahead");    r.append(mod.saved_wip("claude6", "5", None))
mod.gh = fake("behind");   r.append(mod.saved_wip("claude6", "5", B))
mod.gh = fake("identical"); r.append(mod.saved_wip("claude6", "5", B))
mod.gh = fake("ahead", False); r.append(mod.saved_wip("claude6", "5", B))
iss = {"title": "t", "body": "b", "labels": []}
t = lambda br, w: "origin/wip/" in mod.build_prompt("claude6", 5, iss, None, br, wip=w)
print(r[0], r[1], r[2], r[3], r[4], t(B, r[0]), t(None, r[1]))
PYEOF
)
if [ "$out" = "wip/claude6/5-x None None None None True False" ]
then ok "wip line: resumed+ahead only; fresh, merged-in, absent get none (#1544)"
else no "wip line cases wrong: $out"; fi
# #1782: saved branch from any worker, newest first, done PRs skipped
out=$(python3 -I - <<'PYEOF'
import importlib.machinery as m, importlib.util as u, sys
sys.path.insert(0, "tools")
l = m.SourceFileLoader("rs", "tools/route-start"); mod = u.module_from_spec(u.spec_from_loader("rs", l)); l.exec_module(mod)
mod.config = lambda k: "o/r"
names = "claude4/7-new\nclaude5/7-old\nevil/7-x;rm\nclaude2/77-y\n"
mod.gh = lambda *a: names if "graphql" in a else ""
r = []
mod.pr_done = lambda b: False;               r.append(mod.saved_branch("claude5", "7"))
mod.pr_done = lambda b: b == "claude4/7-new"; r.append(mod.saved_branch("claude5", "7"))
mod.pr_done = lambda b: True;                r.append(mod.saved_branch("claude5", "7"))
def die(*a): raise SystemExit(1)
mod.gh = die;                                r.append(mod.saved_branch("claude5", "7"))
print(*r)
PYEOF
)
if [ "$out" = "claude4/7-new claude5/7-old None None" ]
then ok "saved branch: any worker, newest wins, done/odd skipped (#1782)"
else no "saved branch lookup wrong: $out"; fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
