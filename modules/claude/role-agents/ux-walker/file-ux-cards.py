#!/usr/bin/python3 -I
"""File the cards the UX walker found (#1050, phase 8 of #914).

Usage: file-ux-cards.py [--input FILE] [--dry-run]

Input (stdin or FILE), the walker's findings:
  {"findings": [{"key": "ux:PAGE:RULE:ELEMENT", "title": "...", "body": "...",
                 "kind": "rule" | "judgment" | "flow",
                 "fix_file": "one/file.css", "test": "named test"}]}
fix_file and test are optional and only matter for kind "rule".
Plan wiki/plans/ux-walker.md decisions 4 and 9. Reuses file-role-cards.py
(board add, role:ux label, secretary item, tempfile body) and adds:
- seen.json: key -> {count, last}; +1 per run the key is in the input.
  A "judgment" finding or a failed "flow" is filed at count 2, a "rule"
  violation at count 1.
- dedup against: open cards (key in a title), closed role:ux cards of the
  last 30 days, known-ok.json (keys of closed cards labeled wontfix, kept
  forever, refreshed each run) and proposals.jsonl rows of the last 30 days.
- at most 3 cards per run, rule violations first, then failed flows, then
  judgment. Labels: role:ux, manager, P4; worker-ok only for a "rule" with
  fix_file (one path) and test.
Memory is STATE_DIR/roles/ux/. Env as file-role-cards.py (BOARD, SECRETARY,
GH, CI_REPO, REPO, STATE_DIR). UX_MAX_CARDS=0 is a dry run, 1 to 3 lowers
the cap (#1315). STOP-ALL skips (exit 0). Exit 0 ok, 2 error.
"""
import datetime, importlib.util, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "file_role_cards", os.path.join(HERE, "..", "file-role-cards.py"))
FRC = importlib.util.module_from_spec(spec)
spec.loader.exec_module(FRC)
RUN, CI = FRC.RUN, FRC.CI

NAME = "ux"
MAX_CARDS = 3


def card_cap(env=None):
    """UX_MAX_CARDS (#1315): 0 = dry run, 1 to 3 lowers the cap; bad = 3."""
    v = (os.environ if env is None else env).get("UX_MAX_CARDS", "")
    return int(v) if v in ("0", "1", "2", "3") else MAX_CARDS
DAYS = 30
NEED = {"rule": 1, "flow": 2, "judgment": 2}  # seen count that files a card
ORDER = {"rule": 0, "flow": 1, "judgment": 2}
KEY_RE = re.compile(r"[\w.:/#-]{%d,80}" % FRC.MIN_KEY)  # no spaces: the title starts with it
NTH_RE = re.compile(r"-nth-of-type-\d+")
FILE_RE = re.compile(r"[\w./-]{1,150}")
VIEW_RE = re.compile(r"(-(?:open|scroll|390|375|dark|light))+$")
MEM = os.path.join(FRC.STATE_DIR, "roles", NAME)


def card_key(key):
    """Card #3842 (part of #1728): one card per page element, not per view.
    ux:list-open:tap44:#help and ux:list-scroll:tap44:#help -> ux:list:tap44:#help."""
    p = key.split(":", 2)
    if len(p) == 3 and p[0] == "ux" and ":" in p[2]:
        p[1] = VIEW_RE.sub("", p[1]) or p[1]
    return ":".join(p)


def ts(t):
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


def parse_ts(s):
    try:
        return datetime.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=datetime.timezone.utc)
    except (TypeError, ValueError):
        return None


def recheck(findings):
    """Untrusted walker output -> safe findings (bad ones skipped, said on stderr)."""
    out, by_key = [], {}
    for i, f in enumerate(findings if isinstance(findings, list) else []):
        if not (isinstance(f, dict)
                and all(isinstance(f.get(k), str) for k in ("key", "title", "body"))
                and f.get("kind") in NEED):
            print(f"skipped finding {i}: wrong shape", file=sys.stderr)
            continue
        # Card NS (#3358, part of #1728): rows of one list differ only in
        # ':nth-of-type(N)' (facts.py), so drop it: one card per rule+list.
        key = card_key(NTH_RE.sub("", RUN.clean(f["key"], 80, False)))
        view = f["key"].split(":")[1] if f["key"].count(":") >= 3 else ""
        title = RUN.clean(f["title"], RUN.MAX_TITLE, False)
        if not KEY_RE.fullmatch(key):
            print(f"skipped finding {i}: bad key {key!r}", file=sys.stderr)
            continue
        if not title:
            print(f"skipped finding {i}: empty title", file=sys.stderr)
            continue
        if key in by_key:  # a repeat row: keep the first, count it
            by_key[key]["rows"] += 1
            if view and view not in by_key[key]["views"]:
                by_key[key]["views"].append(view)
            print(f"skipped finding {i}: repeated key", file=sys.stderr)
            continue
        body = RUN.clean(f["body"], RUN.MAX_BODY, True)
        fix, test = f.get("fix_file"), RUN.clean(str(f.get("test") or ""), 200, False)
        one = isinstance(fix, str) and FILE_RE.fullmatch(fix) is not None
        worker_ok = f["kind"] == "rule" and one and bool(test)
        if worker_ok:
            body += f"\n\nOne-file fix: {fix}\nTest that catches it: {test}"
        by_key[key] = {"key": key, "kind": f["kind"], "worker_ok": worker_ok, "body": body,
                       "title": f"{key}: {title}"[:RUN.MAX_TITLE], "rows": 1,
                       "views": [view] if view else []}
        out.append(by_key[key])
    for it in out:
        if it["rows"] > 1:
            it["body"] += f"\n\n{it['rows']} rows had this problem."
        if len(it["views"]) > 1:
            it["body"] += "\n\nSeen in views: " + ", ".join(it["views"])
        del it["rows"], it["views"]
    return out


def read_json(name, default):
    try:
        with open(os.path.join(MEM, name), encoding="utf-8") as fh:
            d = json.load(fh)
        return d if isinstance(d, type(default)) else default
    except (OSError, ValueError):
        return default


def write_json(name, data):
    os.makedirs(MEM, exist_ok=True)
    path = os.path.join(MEM, name)
    with open(path + ".tmp", "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=1, sort_keys=True)
    os.replace(path + ".tmp", path)


def closed_cards():
    """Closed role:ux cards (newest 200): [{title, labels, closed}]."""
    CI.resolve_repos()
    if not CI.BOARD_REPO:
        raise RuntimeError("no board repo (REPO in env or board.env)")
    import subprocess
    r = subprocess.run([os.environ.get("GH") or "gh", "issue", "list", "-R", CI.BOARD_REPO,
                        "--state", "closed", "--label", f"role:{NAME}", "--limit", "200",
                        "--json", "title,labels,closedAt"], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError("closed card list failed: " + (r.stderr or r.stdout).strip()[:200])
    try:
        rows = json.loads(r.stdout or "[]")
        return [{"title": str(c.get("title") or ""),
                 "labels": [str(l.get("name")) for l in c.get("labels") or []],
                 "closed": parse_ts(c.get("closedAt"))} for c in rows]
    except (ValueError, AttributeError, TypeError) as e:
        raise RuntimeError(f"closed card list is not the expected JSON: {e}")


def title_keys(titles):
    """Set of card_key()s named in card titles (any title format)."""
    return {card_key(k.rstrip(":")) for t in titles
            for k in re.findall(r"ux:[\w.:/#-]+", t.lower())}


def key_of(title):
    """Our titles start with the key (recheck)."""
    return title.split(" ", 1)[0].rstrip(":")


def recent_proposals(cutoff):
    keys = set()
    try:
        with open(os.path.join(MEM, "proposals.jsonl"), encoding="utf-8") as fh:
            for line in fh:
                try:
                    p = json.loads(line)
                except ValueError:
                    continue
                t = parse_ts(p.get("t"))
                if p.get("issue") and t and t >= cutoff and isinstance(p.get("key"), str):
                    keys.add(p["key"].lower())
    except OSError:
        pass
    return keys


def main(argv, stdin=None):
    args = list(argv)
    dry = "--dry-run" in args or card_cap() == 0
    if "--dry-run" in args:
        args.remove("--dry-run")
    src = None
    if "--input" in args:
        i = args.index("--input")
        src = args[i + 1] if i + 1 < len(args) else None
        del args[i:i + 2]
    if args or ("--input" in argv and not src):
        print(next(x for x in __doc__.splitlines() if x.startswith("Usage")), file=sys.stderr)
        return 2
    if os.path.exists(os.path.join(FRC.STATE_DIR, "STOP-ALL")):
        print("STOP-ALL set; skipping")
        return 0
    try:
        if src:
            with open(src, encoding="utf-8") as fh:
                raw = fh.read()
        else:
            raw = (stdin or sys.stdin).read()
        data = json.loads(raw)
        if not isinstance(data, dict):
            raise ValueError("input is not a JSON object")
    except (OSError, ValueError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    items = recheck(data.get("findings"))
    now = datetime.datetime.now(datetime.timezone.utc)
    cutoff = now - datetime.timedelta(days=DAYS)
    try:
        titles = CI.open_titles()
        closed = closed_cards()
    except RuntimeError as e:
        print(f"error: {e}", file=sys.stderr)  # never file blind
        return 2
    known = set(read_json("known-ok.json", []))
    # Old cards and rows carry per-view keys: compare on card_key (#3842).
    known = {card_key(k.lower()) for k in known}
    known |= {card_key(key_of(c["title"]).lower()) for c in closed if "wontfix" in c["labels"]}
    recent = title_keys(c["title"] for c in closed if c["closed"] and c["closed"] >= cutoff)
    recent_keys = {card_key(k) for k in recent_proposals(cutoff)}
    titles = title_keys(titles)
    seen = read_json("seen.json", {})
    for it in items:  # one more run with this key
        old = seen.get(it["key"])
        it["count"] = (old.get("count", 0) if isinstance(old, dict) else 0) + 1
        seen[it["key"]] = {"count": it["count"], "last": ts(now)}
    seen = {k: v for k, v in seen.items()  # forget keys unseen for a long time
            if (parse_ts(v.get("last")) or now) >= now - datetime.timedelta(days=90)}
    todo = []
    for it in sorted(items, key=lambda x: ORDER[x["kind"]]):  # sorted() is stable
        k = it["key"].lower()
        if it["count"] < NEED[it["kind"]]:
            print(f"wait: {it['key']} seen {it['count']} of {NEED[it['kind']]}")
        elif k in known:
            print(f"known-ok: {it['key']}")
        elif k in recent_keys or k in titles or k in recent:
            print(f"dup: {it['key']}")
        else:
            todo.append(it)
    todo = todo[:card_cap() or MAX_CARDS]
    if dry:
        for it in todo:
            print(f"would file: {it['title']} worker-ok={it['worker_ok']} key={it['key']}")
        return 0
    write_json("seen.json", seen)
    write_json("known-ok.json", sorted(known))
    rows = []
    try:
        for n, it in enumerate(todo):
            if n == 0:
                FRC.ensure_label(f"role:{NAME}")
            card = {"title": it["title"], "body": it["body"],
                    "labels": [f"role:{NAME}", "manager", "P4"]
                    + (["worker-ok"] if it["worker_ok"] else [])}
            num = FRC.file_one(card)
            print(f"filed #{num}: {it['title']}")
            rows.append({"t": ts(datetime.datetime.now(datetime.timezone.utc)),
                         "key": it["key"], "issue": num})
            r = CI.run_tool("secretary", "add-local", "role",
                            f"Role {NAME}: #{num} {it['title']}", it["body"])
            if r.returncode:
                print("secretary add-local failed: "
                      + (r.stderr or r.stdout).strip()[:200], file=sys.stderr)
    except RuntimeError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    finally:
        if rows:
            with open(os.path.join(MEM, "proposals.jsonl"), "a", encoding="utf-8") as fh:
                for r in rows:
                    fh.write(json.dumps(r) + "\n")
        # Journal gets the count even when 0 (#1233, Agents view).
        FRC.RUN.stamp_cards_filed(MEM, len(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
