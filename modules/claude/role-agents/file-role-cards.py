#!/usr/bin/python3 -I
"""File the cards a role agent proposed (#988, phase 5 of #978).

Usage: file-role-cards.py NAME [--input FILE] [--dry-run]

Reads the runner's JSON ({"cards": [{"key","title","body","labels"}]})
from stdin or FILE. Phase 4 trigger: run-role-agent.py NAME | file-role-cards.py NAME
Every card is checked again (plan decision 8: defense in depth) with the
runner's own caps and label list. A card with a key under 6 chars is skipped
(it would match worker names and labels in `board list`, and an empty key
matches every line). The key is forced into the title: if missing, the
title becomes "KEY: TITLE" (cut to 100, key kept). A card whose key (lowercased)
is inside an open card title is a dupe: skipped, same rule as
tools/report-ci-health. Others are filed with `board add Queued`
(labels role:NAME, manager + allowed ones; each is created in the
board repo first, `board add` needs existing labels) and queued as a `role` item in
the secretary. Each card gets one line in
STATE_DIR/roles/NAME/proposals.jsonl. --dry-run calls nothing.
Env: BOARD, SECRETARY, GH (tool paths, for tests), CI_REPO, REPO, STATE_DIR.
Then stamps cards_filed and cards_filed_today into the newest journal
file (#1233). Skips (exit 0) while STOP-ALL exists. Exit 0 ok, 2 error.
"""
import datetime, importlib.machinery, importlib.util, json, os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.abspath(os.path.join(HERE, "..", "..", "..", "tools"))
MIN_KEY = 6  # shorter keys match worker names and labels in `board list`


def load(path, name):
    spec = importlib.util.spec_from_loader(
        name, importlib.machinery.SourceFileLoader(name, path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


RUN = load(os.path.join(HERE, "run-role-agent.py"), "run_role_agent")
CI = load(os.path.join(TOOLS, "report-ci-health"), "report_ci_health")
STATE_DIR = RUN.STATE_DIR


def flake_proven(body):
    """ci.md rule: 2+ distinct 'branch NAME' or 'passed on rerun' (#3048).
    NAME counts only if it looks like a real branch: it has '/', '-' or a
    digit, or is main/master. So prose like 'branch as' is no branch
    (#3041, #3061)."""
    names = {m.lower() for m in re.findall(r"\bbranch[ :]+`?([\w./-]+)", body, re.I)
             if re.search(r"[/\-0-9]", m) or m.lower() in ("main", "master")}
    return len(names) >= 2 or bool(re.search(r"passed on (a )?rerun", body, re.I))


def recheck(cards, name):
    """Untrusted runner output -> safe cards. Dropped: keys under MIN_KEY
    chars. The key is forced into the title (dedup matches on it)."""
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
        if len(key) < MIN_KEY:
            print(f"skipped card {i}: key {key!r} shorter than {MIN_KEY} chars",
                  file=sys.stderr)
            continue
        if not title:
            print(f"skipped card {i}: empty title", file=sys.stderr)
            continue
        if key.lower() not in title.lower():
            title = f"{key}: {title}"[:RUN.MAX_TITLE]
            if key.lower() not in title.lower():  # key itself near the cap
                title = key[:RUN.MAX_TITLE]
        if "flake" in c["labels"] and not flake_proven(c["body"]):
            print(f"skipped card {i}: flake needs 2 distinct branches or a "
                  "same-sha rerun pass (ci.md)", file=sys.stderr)
            continue
        labels = [f"role:{name}", "manager"]
        for x in c["labels"]:
            if isinstance(x, str) and x in RUN.LABELS and x not in labels:
                labels.append(x)
        out.append({"key": key, "title": title, "labels": labels,
                    "body": RUN.clean(c["body"], RUN.MAX_BODY, True)})
    return out[:RUN.MAX_CARDS]


def ensure_label(label):
    """`board add` needs the label to exist: create it. Never
    --force: that rewrites an existing label's text and color (#3013);
    "already exists" counts as ok. Once per run, in the board's repo."""
    CI.resolve_repos()
    if not CI.BOARD_REPO:
        raise RuntimeError("no board repo (REPO in env or board.env)")
    r = subprocess.run([os.environ.get("GH") or "gh", "label", "create", label,
                        "-R", CI.BOARD_REPO, "-d",
                        "Role agent card (file-role-cards.py)"],
                       capture_output=True, text=True)
    if r.returncode and "already exists" not in (r.stderr + r.stdout):
        raise RuntimeError(f"label create {label} failed: "
                           + (r.stderr or r.stdout).strip()[:200])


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
    cards = recheck(data.get("cards"), name)
    if dry:
        for c in cards:
            print(f"would file: {c['title']} [{', '.join(c['labels'])}] key={c['key']}")
        return 0
    rows = []
    try:
        titles = CI.open_titles()
        made = set()  # labels created this run
        for c in cards:
            now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            if any(c["key"].lower() in t for t in titles):
                print(f"dup: {c['key']}")
                rows.append({"t": now, "key": c["key"], "dup": True})
                continue
            # Every label the card passes must exist (#3002): `board
            # add` fails on a missing one (e.g. ci).
            for lb in c["labels"]:
                if lb not in made:
                    ensure_label(lb)
                    made.add(lb)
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
        # Journal gets the count even when 0 (#1233, Agents view).
        RUN.stamp_cards_filed(os.path.join(STATE_DIR, "roles", name),
                              sum(1 for r in rows if "issue" in r))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
