#!/usr/bin/python3 -I
"""File the cards a role agent proposed (#988, phase 5 of #978).

Usage: file-role-cards.py NAME [--input FILE] [--dry-run]

Reads the runner's JSON ({"cards": [{"key","title","body","labels"}]})
from stdin or FILE. Phase 4 trigger: run-role-agent.py NAME | file-role-cards.py NAME
Every card is checked again (plan decision 8: defense in depth) with the
runner's own caps and label list. A card with an empty key is skipped
(an empty key would match every title). A card whose key (lowercased)
is inside an open card title is a dupe: skipped, same rule as
tools/report-ci-health. Others are filed with `board add Queued`
(labels role:ci, manager + allowed ones) and queued as a `role` item in
the secretary. Each card gets one line in
STATE_DIR/roles/NAME/proposals.jsonl. --dry-run calls nothing.
Env: BOARD, SECRETARY (tool paths, for tests), STATE_DIR.
Skips (exit 0) while STOP-ALL exists. Exit 0 ok, 2 error.
"""
import datetime, importlib.machinery, importlib.util, json, os, re, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.abspath(os.path.join(HERE, "..", "..", "..", "tools"))
FIXED_LABELS = ("role:ci", "manager")


def load(path, name):
    spec = importlib.util.spec_from_loader(
        name, importlib.machinery.SourceFileLoader(name, path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


RUN = load(os.path.join(HERE, "run-role-agent.py"), "run_role_agent")
CI = load(os.path.join(TOOLS, "report-ci-health"), "report_ci_health")
STATE_DIR = RUN.STATE_DIR


def recheck(cards):
    """Untrusted runner output -> safe cards (empty keys dropped)."""
    out = []
    for i, c in enumerate(cards if isinstance(cards, list) else []):
        if not (isinstance(c, dict)
                and all(isinstance(c.get(k), str) for k in ("key", "title", "body"))
                and isinstance(c.get("labels"), list)):
            print(f"skipped card {i}: wrong shape", file=sys.stderr)
            continue
        key = RUN.clean(c["key"], RUN.MAX_TITLE, False)
        title = RUN.clean(c["title"], RUN.MAX_TITLE, False)
        if not key.strip():
            print(f"skipped card {i}: empty key", file=sys.stderr)
            continue
        if not title:
            print(f"skipped card {i}: empty title", file=sys.stderr)
            continue
        labels = list(FIXED_LABELS)
        for x in c["labels"]:
            if isinstance(x, str) and x in RUN.LABELS and x not in labels:
                labels.append(x)
        out.append({"key": key, "title": title, "labels": labels,
                    "body": RUN.clean(c["body"], RUN.MAX_BODY, True)})
    return out[:RUN.MAX_CARDS]


def file_one(c):
    """board add; -> issue number. Body goes through a tempfile."""
    fd, path = tempfile.mkstemp(suffix=".md")
    with os.fdopen(fd, "w") as f:
        f.write(c["body"] + "\n")
    try:
        args = ["board", "add", "Queued", c["title"], "-F", path]
        for x in c["labels"]:
            args += ["--label", x]
        r = CI.run_tool(*args)
    finally:
        os.unlink(path)
    if r.returncode:
        raise RuntimeError("board add failed: " + (r.stderr or r.stdout).strip()[:200])
    m = re.search(r"#(\d+)", r.stdout)
    return int(m.group(1)) if m else 0


def main(argv, stdin=None):
    args = list(argv)
    dry = "--dry-run" in args
    if dry:
        args.remove("--dry-run")
    src = None
    if "--input" in args:
        i = args.index("--input")
        if i + 1 >= len(args):
            args = []
        else:
            src = args[i + 1]
            del args[i:i + 2]
    if len(args) != 1 or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", args[0]):
        print(next(x for x in __doc__.splitlines() if x.startswith("Usage")),
              file=sys.stderr)
        return 2
    name = args[0]
    if os.path.exists(os.path.join(STATE_DIR, "STOP-ALL")):
        print("STOP-ALL set; skipping")
        return 0
    try:
        if src:
            with open(src, encoding="utf-8") as f:
                raw = f.read()
        else:
            raw = (stdin or sys.stdin).read()
        data = json.loads(raw)
        if not isinstance(data, dict):
            raise ValueError("input is not a JSON object")
    except (OSError, ValueError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    cards = recheck(data.get("cards"))
    if dry:
        for c in cards:
            print(f"would file: {c['title']} [{', '.join(c['labels'])}] key={c['key']}")
        return 0
    rows = []
    try:
        titles = CI.open_titles()
        for c in cards:
            now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            if any(c["key"].lower() in t for t in titles):
                print(f"dup: {c['key']}")
                rows.append({"t": now, "key": c["key"], "dup": True})
                continue
            num = file_one(c)
            print(f"filed #{num}: {c['title']}")
            rows.append({"t": now, "key": c["key"], "issue": num})
            titles.append(c["title"].lower())
            r = CI.run_tool("secretary", "add-local", "role",
                            f"Role {name}: #{num} {c['title']}", c["body"])
            if r.returncode:
                print("secretary add-local failed: "
                      + (r.stderr or r.stdout).strip()[:200], file=sys.stderr)
    except RuntimeError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    finally:
        if rows:
            d = os.path.join(STATE_DIR, "roles", name)
            os.makedirs(d, exist_ok=True)
            with open(os.path.join(d, "proposals.jsonl"), "a", encoding="utf-8") as f:
                for r in rows:
                    f.write(json.dumps(r) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
