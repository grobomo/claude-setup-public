#!/bin/sh
# test_check_repo_fingerprints.sh: fakes for the GitHub calls,
# so it needs no network. Prints "passed N, failed M".
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cd "$T"
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0  # #2976
python3 -I - "$HERE/check-repo-fingerprints.py" <<'PY'
import importlib.util as u,sys,os
s=u.spec_from_file_location("c",sys.argv[1])
c=u.module_from_spec(s);s.loader.exec_module(c)
R={"a":["refs/heads/main 1"],"b":[],"mine":["x 2"]}
L=lambda o:sorted(R)
F=lambda o,n:R[n]
open("p.md","w").write("| Project |\n|---|\n| mine | x |\n")
ok=0;bad=0
def t(name,cond):
  global ok,bad
  print(("ok  " if cond else "FAIL ")+name);ok+=cond;bad+=not cond
t("init",c.main(["O","b.md","--init","--exclude","p.md"],L,F)==0)
t("excluded",'mine' not in open("b.md").read())
t("same->0",c.main(["O","b.md","--exclude","p.md"],L,F)==0)
R["a"]=["refs/heads/main 9"]
t("changed->1",c.main(["O","b.md","--exclude","p.md"],L,F)==1)
R["a"]=["refs/heads/main 1"];R["n"]=["y 3"];del R["b"]
t("new+gone->1",c.main(["O","b.md","--exclude","p.md"],L,F)==1)
open("p2.md","w").write("| b |\n| n |\n| mine |\n")
t("excluded after init->0",c.main(["O","b.md","--exclude","p2.md"],L,F)==0)
t("compare skip",c.compare({"b":"1"},{},{"b"})==[])
t("no base->2",c.main(["O","zz.md"],L,F)==2)
t("order-free",c.fingerprint(["b","a"])==c.fingerprint(["a","b"]))
calls=[]
C=lambda b,r:calls.append(r) or True
open("p.md","w").write("| mine |\n")
c.main(["O","b.md","--init"],L,F)
R["a"]=["z 5"]
a=["O","b.md","--card","B"]
t("card once",c.main(a,L,F,C)==1 and c.main(a,L,F,C)==1 and len(calls)==1)
R["n"]=["w 7"]
t("new report->card",c.main(a,L,F,C)==1 and len(calls)==2)
c.main(["O","b.md","--init"],L,F)
t("clean->0",c.main(a,L,F,C)==0)
# #3706: this-host rides in the same gh call as P1
open("fb","w").write('#!/bin/sh\necho "card #5"\n');os.chmod("fb",0o755)
open("fgh","w").write('#!/bin/sh\nprintf "%s " "$@" >> gh.out\n');os.chmod("fgh",0o755)
c.GH=os.path.abspath("fgh");os.environ["COMMS_REPO"]="o/r"
t("card ok",c.open_card(os.path.abspath("fb"),["x"]))
g=open("gh.out").read().split()
t("P1 and this-host in one call",
  "--add-label" in g and g[g.index("--add-label")+1]=="P1,this-host")
print(f"passed {ok}, failed {bad}")
sys.exit(1 if bad else 0)
PY
