"""Security guard: read what the agents did (#1617, plan security-guard.md phase 5).

Pure part, no state and no log: turns agent transcripts (Claude Code
JSONL: one record per line, tool calls inside message.content) and
plain log files into "actions", and matches them against rule files in
activity-rules/*.json. check-security-drift.py `activity` keeps the
read offsets and writes the hash-chained log.

An action is (kind, text): kind is the tool name (Bash, Write, Edit,
WebFetch, ...) or "log" for a plain log line; text is the command, the
file path or URL, or the line. Read only: nothing here writes a file.

A rule file is one JSON object:
  id        stable name (logs count them)
  kinds     regex on the action kind, e.g. "Bash" or "Write|Edit" or ".*"
  pattern   regex on the action text
  severity  low | high
  why       one sentence
  hit       strings the rule must match   (tests/test_activity_scan.sh
  miss      strings it must not match      runs them: a rule with no
                                           hit and miss is refused)
A repeating finding becomes a new file here, not a manual look.
"""
import glob, json, os, re, subprocess

CHUNK = 20_000_000  # bytes read per file per run; the rest waits


def load_rules(rules_dir):
    rules = []
    for p in sorted(glob.glob(os.path.join(rules_dir, "*.json"))):
        with open(p) as f:
            r = json.load(f)
        for k in ("id", "kinds", "pattern", "severity", "why", "hit", "miss"):
            if k not in r:
                raise ValueError("%s: missing %s" % (os.path.basename(p), k))
        if not r["hit"] or not r["miss"]:
            raise ValueError("%s: needs at least one hit and one miss test" % os.path.basename(p))
        r["_kinds"], r["_rx"] = re.compile(r["kinds"] + r"\Z"), re.compile(r["pattern"], re.I)
        rules.append(r)
    return rules


def match(rules, kind, text):
    return [r for r in rules if r["_kinds"].match(kind) and r["_rx"].search(text)]


def actions_from_line(line):
    """[(kind, text)] for one transcript line (bytes). Plain text, not
    JSON, is a log line. Tool calls only: the agent's own words are not
    actions (chat intent is the receptionist feed, phase 2)."""
    try:
        d = json.loads(line)
    except ValueError:
        return [("log", line.decode("utf-8", "replace"))]
    if not isinstance(d, dict):
        return []
    msg = d.get("message")
    content = msg.get("content") if isinstance(msg, dict) else None
    out = []
    if isinstance(content, list):
        for c in content:
            if isinstance(c, dict) and c.get("type") == "tool_use":
                out.append((str(c.get("name", "?")), action_text(c.get("name"), c.get("input") or {})))
    return out


def action_text(name, inp):
    if not isinstance(inp, dict):
        return str(inp)
    if name == "Bash":
        return str(inp.get("command", ""))
    for k in ("file_path", "url", "query", "path", "notebook_path"):
        if k in inp:
            return str(inp[k])
    return json.dumps(inp, sort_keys=True)


def read_new(path, offset, ino):
    """(lines, start, end, ino). Complete lines only (split on \\n, so
    len(line)+1 is the exact byte count); a replaced or truncated file
    starts again from 0. Raises OSError if unreadable."""
    st = os.stat(path)
    if st.st_ino != ino or st.st_size < offset:
        offset = 0
    with open(path, "rb") as f:
        f.seek(offset)
        data = f.read(CHUNK)
    end = data.rfind(b"\n") + 1
    return data[:end].split(b"\n")[:-1], offset, offset + end, st.st_ino


def find_files(spec):
    """spec: colon-separated dirs (globs ok) and files. Returns
    (files, problems). A named dir that cannot be listed is a problem."""
    files, probs = [], []
    for item in filter(None, spec.split(":")):
        for p in sorted(glob.glob(os.path.expanduser(item))):
            if os.path.isdir(p):
                if not os.access(p, os.R_OK | os.X_OK):
                    probs.append(p)
                    continue
                for root, _, names in os.walk(p):
                    files += [os.path.join(root, n) for n in sorted(names)
                              if n.endswith((".jsonl", ".log"))]
            else:
                files.append(p)
    return files, probs


def master_log(kind, level, subject, msg):
    """#2910: one master-log line, part guard (rules in
    modules/pain/master-log-rules/guard.json). Best effort: a missing or
    failing writer changes nothing. The writer de-dups repeats by its
    fingerprint (part, kind, subject). The guard writes events, never rules."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
        "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "guard", kind, str(level), subject,
                        msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def master_log_findings(found):
    """found: [(kind, name, detail)] from find_activity. Each act:RULE:hash
    finding gives guard.finding 2 RULE; a chain break gives level 3."""
    for k, name, detail in found:
        if name.startswith("act:"):
            master_log("guard.finding", 2, name.split(":")[1], detail)
        elif k == "log-broken":
            master_log("guard.chain_broken", 3, "findings-log", detail)
