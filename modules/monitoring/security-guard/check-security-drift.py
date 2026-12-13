#!/usr/bin/env python3
"""Security guard, phase 1 (#258): flag drift of security boundaries.

Reads a manifest of boundary entries, compares each with an approved
baseline, and appends findings to a hash-chained log. Flag only: it
never reverts anything (plan: wiki/plans/security-guard.md).

  check-security-drift.py snapshot            print current values
  check-security-drift.py baseline --approved URL
                                              save baseline, print anchor
  check-security-drift.py check [--anchor SHA] [--report REPO#N]
                                              exit 0 clean, 1 findings
  check-security-drift.py verify-log          exit 0 chain ok, 1 broken

Env: GUARD_MANIFEST (default: manifest.json next to this script),
GUARD_STATE (default ~/.local/state/claude-setup/security-guard),
GUARD_ANCHOR (anchor sha256 when --anchor is not given),
GUARD_SAY (command to post a summary; default tools/secretary say).
"""
import hashlib, json, os, re, subprocess, sys, time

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
    raise ValueError("unknown filter " + kind)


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
        print("warning: %s unreadable: %s" % (n, snap[n]["error"]))
    return 0


def find_drift(anchor):
    """List of (kind, name, detail)."""
    out = []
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
            out.append(("unreadable", name, c["error"]))
        elif "skipped" in c:
            continue
        elif c.get("hash") != b.get("hash"):
            d = "hash %s -> %s" % ((b.get("hash") or "-")[:12], c["hash"][:12])
            if c.get("show"):
                d += " now: " + c["show"]
            out.append(("drift", name, d))
    return out


def cmd_check(anchor, report):
    findings = find_drift(anchor)
    for k, n, d in findings:
        log_append(k, n, d)
    hb = os.path.join(state_dir(), "last-run")
    with open(hb, "w") as f:
        f.write("%d %d\n" % (time.time(), len(findings)))
    rc, msg = verify_log()
    if rc:
        findings.append(("log-broken", "*", msg))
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
        with open(last, "w") as f:
            f.write(key + "\n")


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
        report = None
        i = 1
        while i < len(a):
            if a[i] == "--anchor" and i + 1 < len(a):
                anchor = a[i + 1]; i += 2
            elif a[i] == "--report" and i + 1 < len(a):
                report = a[i + 1]; i += 2
            else:
                print("unknown arg " + a[i], file=sys.stderr); return 2
        return cmd_check(anchor, report)
    if a[0] == "verify-log":
        rc, msg = verify_log()
        print(msg)
        return rc
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
