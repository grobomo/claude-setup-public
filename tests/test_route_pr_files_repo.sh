#!/bin/bash
# #1658: open_pr_files() passes -R (the router's cwd is no git repo);
# and a lint: no default gh pr/issue/run command in tools/ lacks -R.
# S=path overrides the router (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/cwd"
cat >"$T/bin/gh" <<'G'
#!/bin/bash
case " $* " in *" -R o/r "*) echo '[{"number":7,"files":[{"path":"a/b"}]}]';;
*) echo "failed to run git: fatal: not a git repository" >&2; exit 1;; esac
G
chmod +x "$T/bin/gh"
echo "PUBLIC_REPO=o/r" >"$T/good.env"; : >"$T/empty.env"
cat >"$T/t.py" <<'P'
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("r", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", ld))
ld.exec_module(m)
print(m.Router.open_pr_files(m.Router.__new__(m.Router)))
P
runit() { (cd "$T/cwd" && env -u ROUTE_PR_FILES_CMD PATH="$T/bin:$PATH" BOARD_CONFIG="$1" python3 -I "$T/t.py" "$S" 2>&1); }
OUT=$(runit "$T/good.env")
chk "real gh call with -R returns files" '[[ "$OUT" == *"{7: "*"a/b"* ]]'
OUT=$(runit "$T/empty.env")
chk "no PUBLIC_REPO: None, logged" '[[ "$OUT" == *"no PUBLIC_REPO"* && "$OUT" == *None ]]'
# lint: tools/lint-gh-needs-repo (allow-list: its .allow file)
OUT=$("$D/tools/lint-gh-needs-repo" "$D/tools")
chk "no gh pr/issue/run call in tools/ lacks -R" '[ $? = 0 ] && [ -z "$OUT" ]'
mkdir -p "$T/lt"; printf 'gh pr list --state open\n' >"$T/lt/x"
OUT=$("$D/tools/lint-gh-needs-repo" "$T/lt")
chk "lint flags a call without -R" '[[ "$OUT" == x:1:* ]]'
printf 'x = gh("pr", "view", n, "--json", "a")\n' >"$T/lt/y"
OUT=$("$D/tools/lint-gh-needs-repo" "$T/lt")
chk "lint flags a helper-form pr view without a repo" '[[ "$OUT" == *y:1:* ]]'
printf 'x = gh("pr", "view", n, "-R", r)\nz = gh("pr", "view", url, "--json")\n' >"$T/lt/y"
OUT=$("$D/tools/lint-gh-needs-repo" "$T/lt")
chk "lint passes helper form with -R or a URL" '[[ "$OUT" != *y:* ]]'
echo "$P passed, $F failed"; [ "$F" = 0 ]
