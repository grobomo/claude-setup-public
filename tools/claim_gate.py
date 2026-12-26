"""claim_gate: the evidence gate on GitHub replies (#1607, B10a of #1420).

One shared function for every poster of prose (decision 0140):
  problems = claim_gate.check(text, poster)   # [] = allow

A reply that states a result (TRIGGERS) must carry an "Evidence:" or
"Sources:" part. Each entry must be a URL, OWNER/REPO#N, a commit sha,
path:line, or a file saved by tools/keep-output; each is checked to
exist (gh, git, file). No model here: B10b adds that through the hook
point tools/check-claims FILE (exit 0 = allow), called last.
Without a trigger word, Evidence/Sources entries are still checked
(#2707); only the model hook and the trigger rules are skipped. Text
with no entries and no trigger returns [].
Poster route-done (#3166, decision 0069): the router runs as another
user and cannot open a worker's files, so every absolute-path entry (a
keep-output file or an absolute path:line) is refused there; other
posters keep the rules above.
Break-glass: the shared B6 flag (#1597), BREAK_GLASS_FILE or
STATE_DIR/break-glass-pipeline, lines "reason: WHY" and "expires: ISO
time or epoch" (max 4 h). Every use is logged to STATE_DIR/break-glass.log.
"""
import json, os, re, subprocess, tempfile, time
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
MAX_BREAK_GLASS = 4 * 3600

# What counts as stating a result. Kept in tests/fixtures/claim-gate-triggers.txt
# as examples; a word list here is the fast first filter only (B10b judges).
TRIGGERS = re.compile(
    r"\b(fixed|merged|passes|passed|passing|done|works|because)\b"
    r"|\b\d+\s*(%|tests?|files?|lines?|PRs?|cards?|min(utes?)?|s|sec|"
    r"seconds?|hours?|failures?|errors?|commits?)\b", re.I)
# #1646: a "How to test" block (board post_test_steps, PR bodies) is
# instructions to the user ("Tap ok if it works"), not a claim. It runs
# from its heading line to the next "## " heading or the end.
HOWTO = re.compile(r"(?ims)^[ \t#*_]*how to test\b.*?(?=^##[ \t]|\Z)")
SECTION = re.compile(r"(?im)^[ \t>*_-]*(evidence|sources)\s*:[ \t*_]*(.*)$")
# Machine voices post fixed text; they are exempt (listed in
# tests/claim-gate-posters.txt with the reason).
EXEMPT_POSTERS = {"secretary say --as router", "secretary say --as service"}


def state_dir():
    return (os.environ.get("STATE_DIR")
            or os.path.expanduser("~/.local/state/claude-setup"))


def kept_dir():
    return os.path.join(state_dir(), "kept-output")


def log(event, **kw):
    try:
        os.makedirs(state_dir(), exist_ok=True)
        with open(os.path.join(state_dir(), "claim-gate.log"), "a") as f:
            f.write(json.dumps(dict(t=int(time.time()), event=event, **kw)) + "\n")
    except OSError:
        pass


def break_glass(poster):
    """True if the shared flag is valid (reason, unexpired, <= 4 h); logs the use.
    A use that cannot be logged is refused (no unlogged bypass)."""
    path = os.environ.get("BREAK_GLASS_FILE") or os.path.join(
        state_dir(), "break-glass-pipeline")
    try:
        kv = {}
        for ln in open(path, encoding="utf-8").read().splitlines():
            k, sep, v = ln.partition(":")
            if sep and k.strip().lower() in ("reason", "expires"):
                kv.setdefault(k.strip().lower(), v.strip())
        reason, raw = kv.get("reason", ""), kv.get("expires", "")
        if re.fullmatch(r"\d+(?:\.\d+)?", raw):
            exp = float(raw)
        else:
            exp = datetime.fromisoformat(raw.replace("Z", "+00:00")).timestamp()
        now = time.time()
        if not reason or exp <= now or exp > now + MAX_BREAK_GLASS:
            return False
        stamp = datetime.fromtimestamp(now, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        os.makedirs(state_dir(), exist_ok=True)
        with open(os.path.join(state_dir(), "break-glass.log"), "a", encoding="utf-8") as f:
            f.write(f"{stamp} break-glass used: claim_gate | reason: {reason} | poster: {poster}\n")
    except (OSError, ValueError, UnicodeDecodeError):
        return False
    return True


def split(text):
    """(body before the section, [entries]) -- entries None if no section."""
    m = SECTION.search(text)
    if not m:
        return text, None
    entries, rest = [], [m.group(2)]
    for line in text[m.end():].splitlines():
        if re.match(r"^\s*([-*]|\d+[.)])\s+\S", line) or (line.startswith((" ", "\t")) and line.strip()):
            rest.append(line)
        elif not line.strip() and len(rest) == 1 and not rest[0].strip():
            continue
        else:
            break
    for chunk in rest:
        chunk = re.sub(r"^\s*([-*]|\d+[.)])\s+", "", chunk)
        for e in re.split(r"[\s,]+", chunk.strip()):
            e = e.strip("`*_()<>;")
            if e:
                entries.append(e)
    return text[:m.start()], entries


def _run(cmd, cwd=None):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=30, cwd=cwd).returncode
    except (OSError, subprocess.TimeoutExpired):
        return 99


def entry_problem(e):
    """None if the entry exists, else why not."""
    root = os.environ.get("CLAIM_GATE_GIT_DIR") or os.path.dirname(HERE)
    if re.fullmatch(r"https?://[^\s/]+\.[^\s/]+\S*", e):
        return None  # shape only; B10b opens it
    m = re.fullmatch(r"([\w.-]+/[\w.-]+)#(\d+)", e)
    if m:
        gh = os.environ.get("GH", "gh")
        repo, n = m.group(1), m.group(2)
        ok = (_run([gh, "api", f"repos/{repo}/issues/{n}", "--silent"]) == 0
              # #1661: a PR of the public repo is not always an issue to gh api
              or _run([gh, "pr", "view", n, "-R", repo]) == 0)
        return None if ok else f"{e}: not found on GitHub"
    if re.fullmatch(r"[0-9a-f]{7,40}", e):
        ok = _run(["git", "cat-file", "-e", e + "^{commit}"], cwd=root) == 0
        return None if ok else f"{e}: no such commit"
    m = re.fullmatch(r"([\w./-]+):(\d+)", e)
    if m:
        p = m.group(1) if os.path.isabs(m.group(1)) else os.path.join(root, m.group(1))
        try:
            n = sum(1 for _ in open(p, errors="replace"))
        except OSError:
            return f"{e}: file not found"
        return None if 1 <= int(m.group(2)) <= n else f"{e}: file has {n} lines"
    kd = os.path.realpath(kept_dir())
    if os.path.isabs(e) and os.path.realpath(e).startswith(kd + os.sep):
        return None if os.path.isfile(e) else f"{e}: saved output file missing"
    return f"{e}: not a URL, OWNER/REPO#N, sha, path:line or keep-output file"


ROUTE_DONE_ABS = ("route-done: the router runs as another user and cannot"
                  " open your files; cite OWNER/REPO#N, a commit sha or a"
                  " repo-relative path:line")


def poster_problem(e, poster):
    """entry_problem plus the per-poster rules (#3166)."""
    if poster == "route-done" and e.startswith("/"):
        return f"{e}: {ROUTE_DONE_ABS}"
    return entry_problem(e)


def check(text, poster):
    """[] = allow; else a list of what is missing (each line is a reason)."""
    if poster in EXEMPT_POSTERS:
        log("exempt", poster=poster)
        return []
    body, entries = split(text)
    body = re.sub(r"(?s)<!--.*?-->", " ", body)  # ask buttons are not claims
    body = HOWTO.sub(" ", body)  # #1646: test steps are instructions
    if not TRIGGERS.search(body):
        # #2707: no trigger word, but listed entries are still checked.
        # Only the model hook and the trigger rules are skipped.
        bad = [p for p in map(lambda e: poster_problem(e, poster), entries or []) if p]
        return [] if break_glass(poster) else bad
    if break_glass(poster):
        return []
    if entries is None:
        return ["states a result (e.g. %r) but has no 'Evidence:' or 'Sources:' part"
                % TRIGGERS.search(body).group(0)]
    if not entries:
        return ["'Evidence:'/'Sources:' part is empty"]
    bad = [p for p in map(lambda e: poster_problem(e, poster), entries) if p]
    if bad:
        return bad
    hook = os.environ.get("CLAIM_GATE_HOOK") or os.path.join(HERE, "check-claims")  # B10b hook point
    if os.access(hook, os.X_OK):
        with tempfile.NamedTemporaryFile("w", suffix=".txt") as f:
            f.write(text)
            f.flush()
            r = subprocess.run([hook, f.name], capture_output=True, text=True)
        if r.returncode:
            return ["check-claims refused: " + (r.stdout + r.stderr).strip()[:500]]
    return []


def require(text, poster):
    """For posters: raise SystemExit(2) with the reasons if refused."""
    probs = check(text, poster)
    if probs:
        log("refused", poster=poster, n=len(probs))
        import sys
        print("refused by the evidence gate (#1607):\n  - "
              + "\n  - ".join(probs)
              + "\nAdd 'Evidence: ENTRY ...' (URL, OWNER/REPO#N,"
              " sha, path:line, or tools/keep-output file).", file=sys.stderr)
        raise SystemExit(2)
