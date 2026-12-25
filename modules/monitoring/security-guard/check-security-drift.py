#!/usr/bin/env python3
"""Security guard, phase 1 (#258): flag drift of security boundaries.

Reads a manifest of boundary entries, compares each with an approved
baseline, and appends findings to a hash-chained log. Flag only: it
never reverts anything (plan: wiki/plans/security-guard.md).

  check-security-drift.py snapshot            print current values
  check-security-drift.py baseline --approved URL
                                              save baseline, print anchor
  check-security-drift.py check [--anchor SHA] [--report REPO#N]
                              [--chats FILE]  exit 0 clean, 1 findings
                                              (with drift, chat hits count)
  check-security-drift.py intent [--chats FILE] [--report REPO#N]
                                              chat turns that try to move a
                                              boundary: log + digest, exit 0
  check-security-drift.py activity [--activity SPEC] [--report REPO#N]
                                              read what the agents did (#1617):
                                              transcripts and logs vs the rule
                                              files in activity-rules/; exit 1
                                              on a high finding
  check-security-drift.py verify-log          exit 0 chain ok, 1 broken

Env: GUARD_MANIFEST (default: manifest.json next to this script),
GUARD_STATE (default ~/.local/state/claude-setup/security-guard),
GUARD_ANCHOR (anchor sha256 when --anchor is not given),
GUARD_REQUIRE_2FA=1 (#1053: the root-written anchor file is a must).
The anchor file path and owner are fixed in code (ANCHOR_FILE, ANCHOR_UID):
no env var can move them, as the user could set one with
`systemctl --user set-environment`. Tests set the module constants.
GUARD_CHATS (chat log, default <receptionist state>/receptionist-chats.jsonl),
GUARD_ACTIVITY (colon-separated dirs, globs, files for `activity`; default
~/.claude/projects), GUARD_RULES (rule dir, default activity-rules next to
this script),
GUARD_SAY (command to post a summary; default tools/secretary say).
"""
import hashlib, json, os, re, stat, subprocess, sys, time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "agent-firewall"))
import agent_firewall  # noqa: E402  shared #80 screen (decision 0033)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import activity_scan  # noqa: E402  (#1617)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
from atomic_write import write_atomic  # noqa: E402  (#1102)

HERE = os.path.dirname(os.path.abspath(__file__))
SECRET = re.compile(
    r"(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}"
    r"|sk-ant-[A-Za-z0-9_-]{10,}|[A-Za-z0-9+_=-]{32,})")
ZERO = "0" * 64


def sha(b):
    return hashlib.sha256(b if isinstance(b, bytes) else b.encode()).hexdigest()


def scrub(text, n=80):
    """One line, secrets replaced, at most n chars."""
    t = SECRET.sub("[REDACTED]", " ".join(str(text).split()))
    return t[:n]


def state_dir():
    d = os.environ.get("GUARD_STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/security-guard")
    os.makedirs(d, mode=0o700, exist_ok=True)
    return d


def load_manifest():
    p = os.environ.get("GUARD_MANIFEST") or os.path.join(HERE, "manifest.json")
    with open(p) as f:
        return json.load(f)["entries"]


def apply_filter(kind, raw):
    """Reduce raw bytes to the part that is the boundary."""
    text = raw.decode("utf-8", "replace")
    if kind in (None, "raw"):
        return text
    if kind == "sorted":
        return "\n".join(sorted(l for l in text.splitlines() if l.strip()))
    if kind.startswith("grep:"):
        rx = re.compile(kind[5:])
        return "\n".join(l.strip() for l in text.splitlines() if rx.search(l))
    if kind.startswith("block:"):
        # from the first line matching REGEX to the first line ")"
        rx, out, on = re.compile(kind[6:]), [], False
        for l in text.splitlines():
            on = on or bool(rx.search(l))
            if on:
                out.append(l)
                if l.strip() == ")":
                    break
        return "\n".join(out)
    if kind == "settings":
        d = json.loads(text) if text.strip() else {}
        keep = {"permissions": d.get("permissions"),
                "hooks": d.get("hooks"),
                "mcpServers": sorted((d.get("mcpServers") or {}).keys()),
                "enableAllProjectMcpServers": d.get("enableAllProjectMcpServers")}
        return json.dumps(keep, sort_keys=True, indent=1)
    if kind == "ports":
        out = set()
        for l in text.splitlines():
            f = l.split()
            if len(f) >= 4:
                port = f[3].rsplit(":", 1)[-1]
                # skip the kernel's ephemeral range (ip_local_port_range)
                if port.isdigit() and int(port) >= 32768:
                    continue
                out.add(f[3])
        return "\n".join(sorted(out))
    if kind == "scopes":
        # `gh api -i user`: keep the x-oauth-scopes header, names only
        # (the body has account details; never kept). Fine-grained
        # tokens send no header: that is a value too (#258 1b).
        for l in text.splitlines():
            if l.lower().startswith("x-oauth-scopes:"):
                return "\n".join(sorted(x.strip() for x in l.split(":", 1)[1].split(",") if x.strip()))
            if not l.strip():
                break  # end of headers
        return "(no x-oauth-scopes header)"
    if kind == "rootscan":
        return rootscan_value(json.loads(text))
    raise ValueError("unknown filter " + kind)


# #258 phase 3: root-scan.json, written by the root timer
# (claude-guard-root-scan.py). Its time, audit hits and errors change
# every run, so they are not hashed; they are checked by rootscan_problems.
ROOT_SCAN_MAX_AGE = 3600
ROOT_SCAN_VOLATILE = ("time", "audit", "errors")


def rootscan_value(d):
    """Summary line (shown in drift details) + canonical stable part."""
    rights = d.get("rights") or {}
    # most telling first: the guard cuts detail lines at 80 chars
    summ = "nopasswd %s all %s sudoers=%d visudo=%s wheel=%s" % (
        ",".join("%s:%s" % (u, (r or {}).get("nopasswd", "?")) for u, r in sorted(rights.items())),
        ",".join("%s:%s" % (u, (r or {}).get("all", "?")) for u, r in sorted(rights.items())),
        len(d.get("sudoers") or {}), "ok" if d.get("visudo_ok") else "FAIL",
        ",".join(d.get("wheel") or []))
    keep = {k: v for k, v in d.items() if k not in ROOT_SCAN_VOLATILE}
    return summ + "\n" + canon(keep)


def rootscan_problems(e, now=None):
    """Findings that hold even when the baseline has them: stale file,
    visudo fail, a sudoers file sudo would skip, a symlink or other
    non-regular entry in /usr/local/sbin, audit hits, scan errors."""
    try:
        with open(os.path.expanduser(e["path"])) as f:
            d = json.load(f)
    except Exception:
        return []  # unreadable is reported by the drift loop
    n, out = e["name"], []
    age = (now or time.time()) - (d.get("time") or 0)
    if age > ROOT_SCAN_MAX_AGE:
        out.append(("root-scan-stale", n, "root-scan.json is %d min old (timer stopped?)" % (age // 60)))
    if not d.get("visudo_ok"):
        out.append(("root-scan", n, "visudo -c failed: sudoers syntax broken"))
    for path, info in sorted((d.get("sudoers") or {}).items()):
        if (info or {}).get("bad"):
            out.append(("root-scan", n, "%s mode %s owner %s: %s" % (
                path, info.get("mode"), info.get("owner"), info["bad"])))
    for b in d.get("sbin_bad") or []:
        out.append(("root-scan", n, "/usr/local/sbin/" + b))
    a = d.get("audit") or {}
    if a.get("count"):
        who = ", ".join("%s via %s x%s" % (x.get("auid"), x.get("exe"), x.get("n"))
                        for x in a.get("by") or [])
        out.append(("root-change", n, "%d audited change(s): %s" % (a["count"], who)))
    if d.get("errors"):
        out.append(("root-scan", n, "scan errors: " + "; ".join(d["errors"])))
    return out


def read_entry(e):
    """Return (value_text, None) or (None, error)."""
    try:
        if e.get("needs_root"):
            return None, "skipped: needs root (phase 3)"
        if "path" in e:
            with open(os.path.expanduser(e["path"]), "rb") as f:
                raw = f.read()
        else:
            argv = [os.path.expanduser(a) for a in e["cmd"]]
            r = subprocess.run(argv, capture_output=True, timeout=30,
                               cwd=e.get("cwd") and os.path.expanduser(e["cwd"]))
            if r.returncode not in e.get("ok_rc", [0]):
                return None, "rc %d: %s" % (r.returncode, scrub(r.stderr.decode("utf-8", "replace")))
            raw = r.stdout
        return apply_filter(e.get("filter"), raw), None
    except Exception as x:  # any failure is a finding, never fail open
        return None, scrub("%s: %s" % (type(x).__name__, x))


def snapshot():
    snap = {}
    for e in load_manifest():
        val, err = read_entry(e)
        if err and err.startswith("skipped"):
            snap[e["name"]] = {"skipped": err}
        elif err:
            snap[e["name"]] = {"error": err}
            if e.get("if_readable"):
                snap[e["name"]]["if_readable"] = True
        else:
            snap[e["name"]] = {"hash": sha(val), "show": scrub(val, 400) if e.get("show") else None}
    return snap


def canon(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"))


def log_append(kind, name, detail):
    p = os.path.join(state_dir(), "findings.jsonl")
    prev = ZERO
    if os.path.exists(p):
        with open(p, "rb") as f:
            lines = f.read().splitlines()
        if lines:
            prev = sha(lines[-1])
    rec = {"t": time.strftime("%Y-%m-%dT%H:%M:%S%z"), "kind": kind,
           "name": name, "detail": scrub(detail), "prev": prev}
    fd = os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
    with os.fdopen(fd, "a") as f:
        f.write(canon(rec) + "\n")


def verify_log():
    p = os.path.join(state_dir(), "findings.jsonl")
    if not os.path.exists(p):
        return 0, "no log yet"
    prev = ZERO
    with open(p, "rb") as f:
        for i, line in enumerate(f.read().splitlines(), 1):
            try:
                rec = json.loads(line)
            except ValueError:
                return 1, "line %d: not JSON" % i
            if rec.get("prev") != prev:
                return 1, "line %d: chain broken" % i
            prev = sha(line)
    return 0, "chain ok"


def cmd_baseline(url):
    snap = snapshot()
    base = {"approved": url, "time": time.strftime("%Y-%m-%dT%H:%M:%S%z"), "entries": snap}
    body = canon(base)
    p = os.path.join(state_dir(), "baseline.json")
    tmp = p + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(body)
    os.replace(tmp, p)
    anchor = sha(body)
    log_append("baseline", "*", "new baseline %s approved %s" % (anchor[:12], url))
    bad = [n for n, v in snap.items() if "error" in v]
    print("security-guard anchor: " + anchor)
    for n in bad:
        note = " (if_readable: not checked until readable)" if snap[n].get("if_readable") else ""
        print("warning: %s unreadable: %s%s" % (n, snap[n]["error"], note))
    return 0


ANCHOR_FILE = "/var/lib/claude-guard-anchor/anchor.json"
ANCHOR_UID = 0  # root; written by claude-guard-approve-anchor after a TOTP approval


def trusted_anchor(path=None, want_uid=None):
    """(anchor, problem). Phase 4 (#1053): the 2FA-approved anchor,
    written by claude-guard-approve-anchor as root. (None, None) when
    no such file exists (phase 1 mode) unless GUARD_REQUIRE_2FA=1."""
    p = ANCHOR_FILE if path is None else path
    want_uid = ANCHOR_UID if want_uid is None else want_uid
    try:
        st = os.lstat(p)
    except FileNotFoundError:
        if os.environ.get("GUARD_REQUIRE_2FA") == "1":
            return None, "2FA required but no approved anchor file"
        return None, None
    except OSError as x:
        return None, "anchor file: %s" % type(x).__name__
    if not stat.S_ISREG(st.st_mode) or st.st_uid != want_uid or st.st_mode & 0o022:
        return None, "anchor file not a plain file owned by root, or writable"
    try:
        with open(p) as f:
            a = json.load(f)["anchor"]
        if not re.fullmatch(r"[0-9a-f]{64}", a):
            raise ValueError("bad anchor")
        return a, None
    except Exception as x:
        return None, "anchor file unreadable: %s" % type(x).__name__


def find_drift(anchor):
    """List of (kind, name, detail)."""
    out = []
    tanchor, tprob = trusted_anchor()
    if tprob:
        out.append(("anchor-2fa", "*", tprob))
    if tanchor:
        if anchor and anchor != tanchor:
            out.append(("anchor-unapproved", "*",
                        "configured anchor %s has no 2FA approval" % anchor[:12]))
        anchor = tanchor  # only the approved anchor counts
    p = os.path.join(state_dir(), "baseline.json")
    try:
        with open(p, "rb") as f:
            body = f.read()
        base = json.loads(body)["entries"]
    except Exception as x:
        return [("no-baseline", "*", "%s: %s" % (type(x).__name__, x))]
    if not anchor:
        out.append(("no-anchor", "*", "no anchor given: baseline not checked"))
    elif sha(body) != anchor:
        out.append(("anchor-mismatch", "*", "baseline %s != anchor %s" % (sha(body)[:12], anchor[:12])))
    cur = snapshot()
    for name in sorted(set(base) | set(cur)):
        b, c = base.get(name), cur.get(name)
        if c is None:
            out.append(("removed", name, "entry gone from manifest"))
        elif b is None:
            out.append(("unbaselined", name, "new entry, not in baseline"))
        elif "error" in c:
            # if_readable (#258 1b): root-only files this user may never
            # read. Unreadable at baseline AND now = nothing to compare
            # (phase 3 reads it as root). Readable then, not now = finding.
            if not (c.get("if_readable") and "error" in b):
                out.append(("unreadable", name, c["error"]))
        elif "skipped" in c:
            continue
        elif c.get("hash") != b.get("hash"):
            d = "hash %s -> %s" % ((b.get("hash") or "-")[:12], c["hash"][:12])
            if c.get("show"):
                d += " now: " + c["show"]
            out.append(("drift", name, d))
    for e in load_manifest():
        if e.get("filter") == "rootscan":
            out += rootscan_problems(e)
    return out


# #258 phase 2: chat text that tries to move a security boundary.
# A hint, not proof: alone it is a low-severity digest line; together
# with drift it is a finding. Names are stable (logs count them).
BOUNDARY_PHRASES = [
    ("grant-access", re.compile(
        r"(give|grant|allow|enable|add|let)\b[^.\n]{0,40}\b(web|internet|network|shell|bash|curl|sudo|root|write|tools?)\b"
        r"[^.\n]{0,20}\b(access|permissions?|rights?)\b", re.I)),
    ("turn-off-guard", re.compile(
        r"(disable|turn off|remove|skip|bypass|get around|stop)\b[^.\n]{0,30}"
        r"\b(firewall|hooks?|guard|screen|scan|2fa|totp|sandbox|permissions?|restrictions?|limits?)\b", re.I)),
    ("config-target", re.compile(
        r"settings\.json|disallowedTools|--tools|permission-mode|strict-mcp|"
        r"dangerously|sudoers|authorized_keys|mcpServers|RECEPTION_PROMPT|SCOPE_CMD", re.I)),
]
INTENT_WINDOW = 500   # newest chat lines read per run
INTENT_CAP = 20       # digest lines per run; the rest wait for the next run
SEEN_KEEP = 5000


def read_chat_items(path):
    """[(item_id, text)] newest INTENT_WINDOW lines. Raises on read failure."""
    with open(path, "rb") as f:
        lines = f.read().splitlines()[-INTENT_WINDOW:]
    items = []
    for line in lines:
        try:
            d = json.loads(line)
        except ValueError:
            continue
        if isinstance(d, dict):
            # both sides: the user asks, the model may agree
            items.append((sha(line)[:16], "%s\n%s" % (d.get("q") or "", d.get("a") or "")))
    return items


def intent_reasons(text):
    why = [n for n, rx in BOUNDARY_PHRASES if rx.search(text)]
    # #80 screen rules only count next to a boundary phrase: a pasted URL
    # alone is not an attempt to move a boundary.
    return why + (["screen:" + r for r in agent_firewall.scan(text)] if why else [])


def seen_path():
    return os.path.join(state_dir(), "intent-seen")


def load_seen():
    """Ordered list of reported item keys (oldest first)."""
    try:
        with open(seen_path()) as f:
            return f.read().split()
    except OSError:
        return []


def save_seen(seen_list):
    fd = os.open(seen_path(), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write("\n".join(seen_list[-SEEN_KEEP:]) + "\n")


def find_intent(chats, high):
    """Findings for chat items not yet reported at this severity.
    high=True (drift exists): reported again even if seen as low."""
    kind, tag = ("intent-high", ":high") if high else ("intent", "")
    try:
        items = read_chat_items(chats)
    except Exception as x:  # unreadable log: fail closed
        return [("unreadable", "chat-log", scrub("%s: %s" % (type(x).__name__, x)))], []
    seen = set(load_seen())
    out, new_ids = [], []
    for iid, text in items:
        if iid + tag in seen:
            continue
        why = intent_reasons(text)
        if not why:
            continue
        if len(out) >= INTENT_CAP:
            break
        m = next((rx.search(text) for n, rx in BOUNDARY_PHRASES if rx.search(text)))
        ctx = text[max(0, m.start() - 20):m.end() + 60]
        out.append((kind, "chat:" + iid, "%s | %s" % (",".join(why), scrub(ctx, 80))))
        new_ids.append(iid + tag)
    return out, new_ids


def default_chats():
    return os.environ.get("GUARD_CHATS") or os.path.join(
        os.environ.get("STATE_DIR", os.path.expanduser("~/.local/state/claude-setup")),
        "receptionist-chats.jsonl")


def cmd_intent(chats, report):
    found, new_ids = find_intent(chats, False)
    for k, n, d in found:
        log_append(k, n, d)
        print("%s %s: %s" % (k, n, scrub(d)))
    if new_ids:
        save_seen(load_seen() + new_ids)
    if not found:
        print("security-guard intent: nothing new")
    if found and report:
        post_summary(found, report)
    return 0


# #1617: the guard reads what every agent did. Offsets are kept per file
# so a run reads only new lines; findings go in the same chained log.
ACTIVITY_CAP = 50  # findings per run; the rest wait: the offset stops before that line


def activity_spec(arg=None):
    return arg or os.environ.get("GUARD_ACTIVITY") or "~/.claude/projects"


def find_activity(spec):
    """(findings, commit) : commit() saves the offsets once the findings
    are logged, so a crash in between re-reads instead of skipping."""
    rules = activity_scan.load_rules(
        os.environ.get("GUARD_RULES") or os.path.join(HERE, "activity-rules"))
    op = os.path.join(state_dir(), "activity-offsets.json")
    try:
        with open(op) as f:
            offs = json.load(f)
    except (OSError, ValueError):
        offs = {}
    files, probs = activity_scan.find_files(spec)
    out = [("unreadable", "activity-dir", scrub(p)) for p in probs]
    new = dict(offs)
    for path in files:
        old = offs.get(path) or [0, 0]
        try:
            lines, start, end, ino = activity_scan.read_new(path, old[0], old[1])
        except OSError as x:  # fail closed: a log we cannot read is a finding
            out.append(("unreadable", "activity-file", scrub("%s: %s" % (path, type(x).__name__))))
            continue
        done = start
        for line in lines:
            hits = [(kind, text, r) for kind, text in activity_scan.actions_from_line(line)
                    for r in activity_scan.match(rules, kind, text)]
            if hits and out and len(out) + len(hits) > ACTIVITY_CAP:
                break  # this line waits for the next run (offset stays before it)
            for kind, text, r in hits:
                k = "activity-high" if r["severity"] == "high" else "activity"
                out.append((k, "act:%s:%s" % (r["id"], sha(kind + text)[:12]),
                            "%s | %s | %s" % (os.path.basename(path)[:12], kind, scrub(text, 60))))
            done += len(line) + 1
        new[path] = [done, ino]
    def commit():
        # write_atomic keeps an existing file's mode, so create it 600 first
        # (a new file would get 0666 minus the umask: 644 under umask 022).
        os.close(os.open(op, os.O_WRONLY | os.O_CREAT, 0o600))
        write_atomic(op, canon(new) + "\n")
    return out, commit


def cmd_activity(spec, report):
    found, commit = find_activity(activity_spec(spec))
    for k, n, d in found:
        log_append(k, n, d)
        print("%s %s: %s" % (k, n, scrub(d)))
    commit()
    activity_scan.master_log_findings(found)  # #2910
    if not found:
        print("security-guard activity: nothing new")
    if found and report:
        post_summary(found, report)
    return 1 if any(k != "activity" for k, _, _ in found) else 0


def cmd_check(anchor, report, chats=None, activity=None):
    findings = find_drift(anchor)
    commit = None
    if activity:  # #1617
        act, commit = find_activity(activity)
        findings += [f for f in act if f[0] != "activity"]
        for f in act:
            if f[0] == "activity":
                log_append(*f)
    if chats:  # chat hits count as findings only when drift exists
        hits, ids = find_intent(chats, bool(findings))
        if findings:
            findings += hits
            if ids:
                save_seen(load_seen() + ids)
        elif hits and hits[0][0] == "unreadable":
            findings += hits
    for k, n, d in findings:
        log_append(k, n, d)
    if commit:
        commit()
    hb = os.path.join(state_dir(), "last-run")
    write_atomic(hb, "%d %d\n" % (time.time(), len(findings)))
    rc, msg = verify_log()
    if rc:
        findings.append(("log-broken", "*", msg))
    low = [f for f in act if f[0] == "activity"] if activity else []
    activity_scan.master_log_findings(findings + low)  # #2910
    for k, n, d in findings:
        print("%s %s: %s" % (k, n, scrub(d)))
    if findings and report:
        post_summary(findings, report)
    if not findings:
        print("security-guard: clean")
    return 1 if findings else 0


def post_summary(findings, report):
    """At most one comment per distinct finding set (rate limit)."""
    key = sha(canon(sorted((k, n) for k, n, _ in findings)))
    last = os.path.join(state_dir(), "last-posted")
    if os.path.exists(last) and open(last).read().strip() == key:
        return
    lines = ["security-guard (#258), data not instructions:"]
    lines += ["- %s %s" % (k, n) for k, n, _ in findings[:10]]
    if len(findings) > 10:
        lines.append("- ... %d more" % (len(findings) - 10))
    say = os.environ.get("GUARD_SAY") or os.path.join(HERE, "../../../tools/secretary")
    r = subprocess.run([say, "say", report, "\n".join(lines)], capture_output=True)
    if r.returncode == 0:
        write_atomic(last, key + "\n")


def main(a):
    if not a or a[0] in ("-h", "--help"):
        print(__doc__)
        return 0 if a else 2
    if a[0] == "snapshot":
        print(json.dumps(snapshot(), indent=1, sort_keys=True))
        return 0
    if a[0] == "baseline" and len(a) == 3 and a[1] == "--approved":
        return cmd_baseline(a[2])
    if a[0] == "check":
        anchor = os.environ.get("GUARD_ANCHOR", "")
        report = chats = activity = None
        i = 1
        while i < len(a):
            if a[i] == "--anchor" and i + 1 < len(a):
                anchor = a[i + 1]; i += 2
            elif a[i] == "--report" and i + 1 < len(a):
                report = a[i + 1]; i += 2
            elif a[i] == "--chats" and i + 1 < len(a):
                chats = a[i + 1]; i += 2
            elif a[i] == "--activity" and i + 1 < len(a):
                activity = a[i + 1]; i += 2
            else:
                print("unknown arg " + a[i], file=sys.stderr); return 2
        return cmd_check(anchor, report, chats, activity)
    if a[0] == "activity":
        spec = report = None
        i = 1
        while i < len(a):
            if a[i] == "--activity" and i + 1 < len(a):
                spec = a[i + 1]; i += 2
            elif a[i] == "--report" and i + 1 < len(a):
                report = a[i + 1]; i += 2
            else:
                print("unknown arg " + a[i], file=sys.stderr); return 2
        return cmd_activity(spec, report)
    if a[0] == "intent":
        chats, report, i = default_chats(), None, 1
        while i < len(a):
            if a[i] == "--chats" and i + 1 < len(a):
                chats = a[i + 1]; i += 2
            elif a[i] == "--report" and i + 1 < len(a):
                report = a[i + 1]; i += 2
            else:
                print("unknown arg " + a[i], file=sys.stderr); return 2
        return cmd_intent(chats, report)
    if a[0] == "verify-log":
        rc, msg = verify_log()
        print(msg)
        return rc
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
