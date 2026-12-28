#!/usr/bin/python3 -I
"""Check that the user's old (archived) repos have not changed (#205).

Each repo's fingerprint is the sha256 of its sorted "ref sha" lines
(every branch and tag). Fetched through the GitHub API, no clone.
A repo that does not change is never re-scanned.

Usage:
  check-repo-fingerprints.py OWNER BASELINE [--exclude FILE] [--init]

  BASELINE  markdown file with a table "| repo | fingerprint |"
            (keep it in a PRIVATE place: repo names are personal)
  --exclude projects.md: repos listed there (Claude's own) are skipped
  --init    write the baseline (first run, or after an investigation)
  --card BOARD  on a NEW report, open a P1 card with tools/board
            (the last report is kept in BASELINE.last, so a lasting
            change opens one card, not one a day)

Exit: 0 no change, 1 change found (report on stdout), 2 error.
"""
import hashlib
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402  (#1102)
GH = os.environ.get("GH", "gh")
ROW = re.compile(r"^\|\s*([A-Za-z0-9._-]+)\s*\|\s*([0-9a-f]{64}|empty)\s*\|")


def gh(*args):
    r = subprocess.run([GH, *args], capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr


def list_repos(owner):
    rc, out, err = gh("repo", "list", owner, "-L", "1000",
                      "--json", "name")
    if rc:
        raise RuntimeError("repo list failed: " + err.strip()[:200])
    return sorted(r["name"] for r in json.loads(out))


def fetch_refs(owner, repo):
    """["refs/heads/main SHA", ...]; [] for an empty repo."""
    rc, out, err = gh("api", "--paginate",
                      f"repos/{owner}/{repo}/git/matching-refs/")
    if rc:
        if "409" in err or "empty" in err.lower():
            return []
        raise RuntimeError(f"{repo}: refs failed: " + err.strip()[:200])
    # --paginate joins pages as "[...][...]"
    refs = []
    for page in re.split(r"(?<=\])\s*(?=\[)", out.strip() or "[]"):
        refs += json.loads(page)
    return [f'{r["ref"]} {r["object"]["sha"]}' for r in refs]


def fingerprint(lines):
    if not lines:
        return "empty"
    return hashlib.sha256("\n".join(sorted(lines)).encode()).hexdigest()


def read_baseline(path):
    base = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = ROW.match(line)
            if m and m.group(1) != "repo":
                base[m.group(1)] = m.group(2)
    return base


def write_baseline(path, owner, prints):
    rows = "".join(f"| {n} | {p} |\n" for n, p in sorted(prints.items()))
    text = ("# Archive: old repos (fingerprints)\n\n"
            f"Owner {owner}. Written by check-repo-fingerprints.py "
            "--init (#205). A change here is unexpected: investigate.\n\n"
            "| repo | fingerprint |\n|---|---|\n" + rows)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def excluded(path):
    """Repo names from the projects.md table (first column)."""
    if not path:
        return set()
    names = set()
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^\|\s*([A-Za-z0-9._-]+)\s*\|", line)
            if m and m.group(1) not in ("Project",):
                names.add(m.group(1))
    return names


def compare(base, now, skip=()):
    """List of report lines; empty means no change.

    Names in skip (excluded repos) are dropped from the baseline
    too: a repo added to projects.md after --init is not "gone".
    """
    base = {n: v for n, v in base.items() if n not in skip}
    out = []
    for n in sorted(set(base) | set(now)):
        if n not in now:
            out.append(f"gone: {n}")
        elif n not in base:
            out.append(f"new: {n}")
        elif base[n] != now[n]:
            out.append(f"changed: {n}")
    return out


def master_log(kind, level, subject, msg):
    """#2976: one master-log line, best effort (like
    check-token-inventory.py): any failure is swallowed."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
        "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "repo-fingerprints", kind, str(level),
                        subject, msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def main(argv, list_fn=list_repos, refs_fn=fetch_refs, card_fn=None):
    rc = _main(argv, list_fn, refs_fn, card_fn)
    if rc == 2:
        master_log("check.failed", 2, "check",
                   "repo fingerprint check failed, see its log")
    return rc


def _main(argv, list_fn, refs_fn, card_fn):
    card_fn = card_fn or open_card
    args = [a for a in argv if not a.startswith("--")]
    init = "--init" in argv
    excl = board = None
    if "--exclude" in argv:
        excl = argv[argv.index("--exclude") + 1]
        args.remove(excl)
    if "--card" in argv:
        board = argv[argv.index("--card") + 1]
        args.remove(board)
    if len(args) != 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    owner, path = args
    try:
        skip = excluded(excl)
        now = {n: fingerprint(refs_fn(owner, n))
               for n in list_fn(owner) if n not in skip}
    except (RuntimeError, OSError, ValueError, KeyError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    if init:
        write_baseline(path, owner, now)
        print(f"baseline written: {len(now)} repo(s)")
        return 0
    try:
        base = read_baseline(path)
    except OSError as e:
        print(f"error: no baseline ({e}); run --init", file=sys.stderr)
        return 2
    report = compare(base, now, skip)
    master_log("check.done", 1, "check",
               f"{len(now)} repo(s) checked, {len(report)} change(s)")
    for r in report:
        state, name = r.split(": ", 1)
        master_log("repo.mismatch", 2, name, f"old repo {state}: {name}")
    last = path + ".last"
    if not report:
        if os.path.exists(last):
            os.remove(last)
        return 0
    text = "\n".join(report)
    print(f"{len(report)} unexpected change(s) in old repos:")
    print(text)
    if board and not same_as_last(last, text):
        if card_fn(board, report):
            write_atomic(last, text)
    return 1


def same_as_last(last, text):
    try:
        with open(last, encoding="utf-8") as f:
            return f.read() == text
    except OSError:
        return False


def open_card(board, report):
    """P1 card on the board; True when it was created."""
    body = ("check-repo-fingerprints found changes in old repos "
            "(#205). Not expected: investigate (who pushed, what "
            "changed, any sign of compromise), then re-run --init.\n\n"
            + "\n".join(f"- {r}" for r in report))
    r = subprocess.run([board, "add", "Queued",
                        "Investigate: old repo changed (P1)", body],
                       capture_output=True, text=True)
    m = re.search(r"#(\d+)", r.stdout)
    if r.returncode or not m:
        print("card failed: " + r.stderr.strip()[:200], file=sys.stderr)
        return False
    repo = os.environ.get("COMMS_REPO")
    if repo:
        gh("issue", "edit", m.group(1), "-R", repo,
           "--add-label", "P1,this-host")  # #3706
    return True


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
