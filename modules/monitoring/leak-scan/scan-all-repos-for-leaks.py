#!/usr/bin/python3 -I
"""Daily leak scan of every repo Claude owns (#205).

Repos: `gh repo list OWNER --topic claude-created` (the inventory
rule). Each is kept as a mirror clone in CACHE and fetched daily.
- every repo: gitleaks on full history (all branches), with the
  repo's own .gitleaksignore (reviewed false positives).
- public repos: also the deny-list scanner on the HEAD tree
  (tools/scan-for-private-data.py; private repos hold names by design).
Also: the topic list must match the wiki/inventory/projects.md
table (drift is a finding), and tools/check-file-modes (report only): loose modes go
on the same card. Prints counts and finding locations, never
the found values.

Usage: scan-all-repos-for-leaks.py OWNER [--card BOARD]
Env: GITLEAKS (binary), CACHE (default ~/.cache/claude-setup/
leak-scan), GH (gh binary), COMMS_REPO (for the P1 label).
Exit 0 clean, 1 findings, 2 error.
"""
import json, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.join(HERE, "..", "..", "..", "tools")
SCANNER = os.path.join(TOOLS, "scan-for-private-data.py")
sys.path.insert(0, TOOLS)
from atomic_write import write_atomic  # noqa: E402  (#1102)
MODES = os.path.join(TOOLS, "check-file-modes")
INVENTORY = os.path.join(HERE, "..", "..", "..", "wiki", "inventory",
                         "projects.md")
GH = os.environ.get("GH", "gh")


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True,
                          timeout=900, **kw)


def list_repos(owner):
    r = run([GH, "repo", "list", owner, "--topic", "claude-created",
             "-L", "200", "--json", "name,visibility,isArchived"])
    if r.returncode:
        raise RuntimeError("gh repo list: " + r.stderr.strip()[:200])
    return [(x["name"], x["visibility"] == "PUBLIC")
            for x in json.loads(r.stdout) if not x["isArchived"]]


def mirror(owner, name, cache):
    d = os.path.join(cache, name + ".git")
    helper = "!" + GH + " auth git-credential"
    url = f"https://github.com/{owner}/{name}.git"
    if not os.path.isdir(d):
        r = run(["git", "-c", "credential.helper=",
                 "-c", "credential.helper=" + helper,
                 "clone", "-q", "--mirror", url, d])
    else:
        r = run(["git", "-c", "credential.helper=",
                 "-c", "credential.helper=" + helper,
                 "-C", d, "fetch", "-q", "--prune", "origin"])
    if r.returncode:
        raise RuntimeError(f"{name}: git: " + r.stderr.strip()[:200])
    return d


def history_findings(gitleaks, repo_dir):
    """gitleaks over all commits; list of 'file:line rule commit'."""
    with tempfile.TemporaryDirectory() as t:
        ign = run(["git", "-C", repo_dir, "show",
                   "HEAD:.gitleaksignore"])
        if ign.returncode == 0:
            with open(os.path.join(t, ".gitleaksignore"), "w") as f:  # plain-write: throwaway temp dir
                f.write(ign.stdout)
        rep = os.path.join(t, "r.json")
        r = run([gitleaks, "git", "--no-banner", "--redact",
                 "--exit-code", "0", "--log-opts=--all",
                 "-i", t, "-r", rep, repo_dir])
        if r.returncode:
            raise RuntimeError("gitleaks: " + r.stderr.strip()[-200:])
        with open(rep) as f:
            data = json.load(f)
    return [f"{x['File']}:{x['StartLine']} {x['RuleID']} "
            f"{x['Commit'][:10]}" for x in data]


def denylist_findings(repo_dir):
    """Deny-list scanner on the HEAD tree; its own output lines."""
    with tempfile.TemporaryDirectory() as t:
        a = subprocess.run(["git", "-C", repo_dir, "archive", "HEAD"],
                           capture_output=True, timeout=300)
        if a.returncode:
            raise RuntimeError("git archive failed")
        x = subprocess.run(["tar", "-x", "-C", t], input=a.stdout,
                           capture_output=True, timeout=300)
        if x.returncode:
            raise RuntimeError("tar failed")
        r = run([sys.executable, "-I", SCANNER, t],
                env=dict(os.environ, REQUIRE_DENYLIST="1"))
    if r.returncode == 2:
        raise RuntimeError("deny-list scanner: " + r.stderr[:200])
    return [l for l in r.stdout.splitlines()
            if l and not l.startswith("scan:")]


def inventory_names(path=INVENTORY):
    """Repo names in the projects.md table (first column)."""
    names = set()
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^\|\s*([A-Za-z0-9][A-Za-z0-9._-]*)\s*\|", line)
            if m and m.group(1) != "Project":
                names.add(m.group(1))
    return names


def inventory_drift(listed, documented):
    """Report lines for repos in only one of the two lists."""
    return ([f"inventory: {n}: topic claude-created but not in "
             "projects.md" for n in sorted(listed - documented)]
            + [f"inventory: {n}: in projects.md but no topic "
               "(or gone)" for n in sorted(documented - listed)])


def scan(owner, cache, gitleaks, repos_fn=list_repos,
         mirror_fn=mirror, hist_fn=history_findings,
         deny_fn=denylist_findings, inv_fn=inventory_names):
    repos = repos_fn(owner)
    report = inventory_drift({n for n, _ in repos}, inv_fn())
    for name, public in repos:
        d = mirror_fn(owner, name, cache)
        report += [f"{name}: history: {h}" for h in hist_fn(gitleaks, d)]
        if public:
            report += [f"{name}: deny-list: {h}" for h in deny_fn(d)]
    return report


def mode_findings():
    """tools/check-file-modes, report only: its 'chmod' lines."""
    r = run([sys.executable, "-I", MODES])
    if r.returncode not in (0, 1):
        raise RuntimeError("check-file-modes: " + r.stderr[:200])
    return ["file-modes: " + l for l in r.stdout.splitlines()
            if l.startswith("chmod ")]


def main(argv, scan_fn=scan, card_fn=None, modes_fn=mode_findings):
    args = list(argv)
    board = None
    if "--card" in args:
        i = args.index("--card")
        if i + 1 >= len(args):
            args = []
        else:
            board = args[i + 1]
            del args[i:i + 2]
    if len(args) != 1:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    cache = os.environ.get("CACHE") or os.path.expanduser(
        "~/.cache/claude-setup/leak-scan")
    os.makedirs(cache, mode=0o700, exist_ok=True)
    gitleaks = os.environ.get("GITLEAKS", "gitleaks")
    try:
        report = scan_fn(args[0], cache, gitleaks) + modes_fn()
    except (RuntimeError, OSError, ValueError, KeyError,
            subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    last = os.path.join(cache, "last-report.txt")
    if not report:
        if os.path.exists(last):
            os.remove(last)
        print("clean")
        return 0
    text = "\n".join(report)
    print(f"{len(report)} finding(s):\n{text}")
    old = open(last).read() if os.path.exists(last) else None
    if board and old != text and (card_fn or open_card)(board, report):
        write_atomic(last, text)
    return 1


def open_card(board, report):
    body = ("scan-all-repos-for-leaks found possible leaks (#205). "
            "Check each: real -> rotate the secret, rewrite or report;"
            " false positive -> add to the repo's .gitleaksignore or "
            "tools/scan-allowlist.txt.\n\n"
            + "\n".join(f"- {r}" for r in report))
    r = run([board, "add", "Queued", "Leak scan findings (P1)", body])
    m = re.search(r"#(\d+)", r.stdout)
    if r.returncode or not m:
        print("card failed: " + r.stderr.strip()[:200], file=sys.stderr)
        return False
    repo = os.environ.get("COMMS_REPO")
    if repo:
        run([GH, "issue", "edit", m.group(1), "-R", repo,
             "--add-label", "P1"])
    return True


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
