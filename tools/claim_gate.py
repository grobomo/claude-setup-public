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
QUOTE_LINE = re.compile(r"(?m)^>[ \t].*$")  # #4581: lines quoted with "> "
HOWTO = re.compile(r"(?ims)^[ \t#*_]*how to test\b.*?(?=^##[ \t]|\Z)")
# #4084: a "Plan:" spec (a line that starts with "Plan:" or "## Plan", after
# an optional "[L4]" style tag) says what will be built: an instruction. A
# bare "## Plan" heading runs to the next "## " heading or the end (like
# HOWTO); any other "Plan:" line stops at the first blank line.
# #4124: the block is no longer dropped whole (a result in the same
# paragraph, 'Plan: x. The bug is fixed.', went unchecked). plan_residue()
# keeps what still reads as a result; see wiki/rca/0046 (Follow-up).
PLAN = re.compile(
    r"(?im)^(?:[ \t>*_-]*(?P<h>\#)[ \t#*_>-]*|[ \t>*_-]*)"
    r"(?:\[[\w -]{1,12}\][ \t]*)?plan\b[ \t*_]*(?::|$)"
    r"(?(h).*?(?=^##[ \t]|\Z)|.*?(?=\n[ \t]*\n|^##[ \t]|\Z))", re.S)
PLAN_HEAD = re.compile(
    r"(?i)^[ \t>*_#-]*(?:\[[\w -]{1,12}\][ \t]*)?plan\b[ \t*_]*:?")
PLAN_HIDE_LINE = re.compile(
    r"(?i)^[ \t>*_-]*(done when|tests?\s*:|acceptance\s*:)")
RESULT_WORD = re.compile(
    r"(?i)^(fixed|merged|pass(es|ed|ing)?|works|done|green)$")
MODALS = {"will", "must", "should", "to_be", "when", "if", "once",
          "until", "after"}
QUOTED = re.compile(r"\"[^\"\n]*\"|'[^'\n]*'|`[^`\n]*`")
COUNT = re.compile(
    r"\b\d+\s*(%|tests?|files?|lines?|PRs?|cards?|min(utes?)?|s|sec|"
    r"seconds?|hours?|failures?|errors?|commits?)\b", re.I)


def plan_residue(m):
    """#4124: the text of a Plan block that is still a result claim."""
    return residue_of(m.group(0))


def residue_of(block):
    """The sentences of BLOCK that still read as a result (#4124)."""
    keep = []
    for n, line in enumerate(block.split("\n")):
        if n == 0:
            line = PLAN_HEAD.sub("", line)
        if PLAN_HIDE_LINE.match(line):
            continue
        for sent in re.split(r"(?<=[.!?])\s+", line):
            sent = COUNT.sub(" ", QUOTED.sub(" ", sent))
            words = re.sub(r"(?i)\bto be\b", "to_be", sent).split()
            words = [re.sub(r"^\W+|\W+$", "", w).lower() for w in words]
            for i, w in enumerate(words):
                if RESULT_WORD.match(w) and not any(
                        x in MODALS for x in words[max(0, i - 2):i + 3]):
                    keep.append(sent)
                    break
    return " " + " ".join(keep) + " "


# #4356 (wiki/rca/0101): the planner
# posts "Plan:" then a blank line, so PLAN ends at once and each item's
# title, Approach:, Unknowns:, Files: and Acceptance: line (instructions)
# went to the extractor. For the planner voice those lines keep only
# their residue_of(); Problem: and Found: lines stay whole (findings).
PLANNER_POSTERS = {"secretary say --as L4 planner"}
PLANNER_PLAN_LINE = re.compile(
    r"(?im)^[ \t>*_-]*(?:\d+\.[ \t]|(?:approach|unknowns|files|acceptance)"
    r"[ \t]*:).*$")


def drop_planner_plan_lines(text):
    """#4356: TEXT with each planner plan line cut to its residue.
    #4435: only above the first Evidence/Sources header, so numbered
    entries ("1. path:line") under it are not cut as item titles."""
    m = SECTION.search(text)
    cut = m.start() if m else len(text)
    return PLANNER_PLAN_LINE.sub(
        lambda m: plan_residue(m).strip(), text[:cut]) + text[cut:]


SECTION = re.compile(r"(?im)^[ \t>*_-]*(evidence|sources)\s*:[ \t*_]*(.*)$")
# #3564: a time promise in a manager post. Needs a fu- record (follow-up).
TIME_PROMISE = re.compile(
    r"\bETA\b|\bby\s+\d{1,2}:\d{2}\b|\bwithin\s+(?:about\s+)?\d+\s*"
    r"(?:min(?:ute)?s?|h(?:ours?)?)\b|\b(?:should|will)\s+start\b", re.I)
FU_ID = re.compile(r"\bfu-[A-Za-z0-9]+\b")
# Posters that are a manager voice: no --as (plain "secretary say"/"done").
MANAGER_POSTERS = {"secretary say", "secretary done"}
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


def _field(path, key):
    try:
        for ln in open(path, encoding="utf-8", errors="replace"):
            if ln.startswith(key + "="):
                return ln.rstrip("\n").split("=", 1)[1]
    except OSError:
        pass
    return ""


def _out(cmd, cwd=None):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=30, cwd=cwd)
        return r.returncode, r.stdout
    except (OSError, subprocess.TimeoutExpired):
        return 99, ""


def _epoch(iso):
    try:
        d = datetime.fromisoformat(iso.strip().replace("Z", "+00:00").replace(" ", "T"))
    except ValueError:
        return None
    return (d if d.tzinfo else d.replace(tzinfo=timezone.utc)).timestamp()


def promise_problems(text):
    """#3564: a manager post that promises a time must name a fu- record
    whose sha is on origin/main, is in the deploy log, and whose due time
    is after the next follow-up timer run. [] = fine."""
    body = re.sub(r"(?s)<!--.*?-->", " ", text)
    body = HOWTO.sub(" ", body)
    m = TIME_PROMISE.search(body)
    if not m:
        return []
    what = "time promise %r" % m.group(0)
    ids = sorted(set(FU_ID.findall(body)))
    if not ids:
        return [what + " but no fu- record named (run tools/follow-up add"
                " --sha SHA, then name the fu- id)"]
    fdir = os.environ.get("FOLLOWUP_DIR") or os.path.join(state_dir(), "follow-up")
    root = os.environ.get("CLAIM_GATE_GIT_DIR") or os.path.dirname(HERE)
    git = os.environ.get("CLAIM_GATE_GIT", "git")
    probs = []
    for fu in ids:
        rec = os.path.join(fdir, fu + ".rec")
        if not os.path.isfile(rec):
            probs.append(f"{fu}: record not found")
            continue
        sha = _field(rec, "sha")
        if not re.fullmatch(r"[0-9a-f]{7,40}", sha):
            probs.append(f"{fu}: record has no sha")
            continue
        if _run([git, "merge-base", "--is-ancestor", sha, "origin/main"], cwd=root) != 0:
            probs.append(f"{fu}: sha {sha} is not on origin/main")
            continue
        try:
            dl = open(os.path.join(state_dir(), "deploy-main.log"), errors="replace").read()
        except OSError:
            dl = ""
        # a batch deploy names only its head after "->": take the last one
        # and require the fix to be at or under it
        heads = re.findall(r"deployed \S+ -> ([0-9a-f]{7,40})", dl)
        if not heads or _run([git, "merge-base", "--is-ancestor", sha, heads[-1]], cwd=root) != 0:
            probs.append(f"{fu}: sha {sha} not under the deployed head (not deployed)")
            continue
        due = _epoch(_field(rec, "due"))
        tcmd = os.environ.get("CLAIM_GATE_TIMERS_CMD") or \
            "systemctl --user list-timers --all --no-legend --no-pager"
        _, tout = _out(["bash", "-c", tcmd])
        nxt = [_epoch(t) for ln in tout.splitlines() if "follow-up" in ln
               for t in re.findall(r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}", ln)[:1]]
        nxt = [t for t in nxt if t]
        if due is None:
            probs.append(f"{fu}: bad due time")
        elif not nxt:
            probs.append(f"{fu}: no follow-up timer found in list-timers")
        elif due <= min(nxt):
            probs.append(f"{fu}: due time is not after the next follow-up timer run")
    return [f"{what}: {p}" for p in probs]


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


EVREF = re.compile(r"(?i)\(evidence\s+(\d+)\)")
NUMBERED = re.compile(r"^\s*(\d+)[.)](?:\s+(.*))?$")


def dangling_refs(text):
    """#4673: '(evidence N)' needs a non-blank entry N; '1. ' alone is refused."""
    m = SECTION.search(text)
    filled, out, n_plain = set(), [], 0
    if m:
        if m.group(2).strip():
            n_plain = len(re.split(r"[\s,]+", m.group(2).strip()))
        for line in text[m.end():].splitlines():
            nm = NUMBERED.match(line)
            if nm:
                if (nm.group(2) or "").strip():
                    filled.add(int(nm.group(1)))
                else:
                    out.append(f"entry {nm.group(1)} is blank: put the"
                               " evidence on that line or drop it")
            elif re.match(r"^\s*[-*]\s+\S", line):
                n_plain += 1
            elif line.strip():
                break
    body = text[:m.start()] if m else text
    for n in sorted({int(r) for r in EVREF.findall(body)}):
        if n not in filled and not (not filled and 1 <= n <= n_plain):
            out.append(f"(evidence {n}) points to no entry {n}:"
                       f" add '{n}. ENTRY' under Evidence:")
    return out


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
    return f"{e}: {GENERIC}"


ROUTE_DONE_ABS = ("route-done: the router runs as another user and cannot"
                  " open your files; cite OWNER/REPO#N, a commit sha or a"
                  " repo-relative path:line")


def poster_problem(e, poster):
    """entry_problem plus the per-poster rules (#3166)."""
    if poster == "route-done" and e.startswith("/"):
        return f"{e}: {ROUTE_DONE_ABS}"
    return entry_problem(e)


GENERIC = "not a URL, OWNER/REPO#N, sha, path:line or keep-output file"


def entry_problems(entries, poster):
    """Reasons for a list of entries. #1728, card NT: words after a valid
    entry are split into entries that each fail with the generic reason,
    which names a stray word, not the cause. Give one reason instead."""
    out, last, stray = [], None, False
    for e in entries:
        p = poster_problem(e, poster)
        if p is None:
            last, stray = e, False
        elif last and p.endswith(GENERIC):
            if not stray:
                out.append(f"{last}: drop the words after {last}"
                           f" (found {e!r}); an entry is one token")
                stray = True
        else:
            out.append(p)
            last, stray = None, False
    return out


def check(text, poster):
    """[] = allow; else a list of what is missing (each line is a reason)."""
    if poster in EXEMPT_POSTERS:
        log("exempt", poster=poster)
        return []
    if poster in MANAGER_POSTERS:
        pp = promise_problems(text)
        if pp:
            return [] if break_glass(poster) else pp
    if poster in PLANNER_POSTERS:  # #4356: before split and the hook
        text = drop_planner_plan_lines(text)
    body, entries = split(text)
    tail = text[len(body):]  # the Evidence/Sources part and what follows it
    body = re.sub(r"(?s)<!--.*?-->", " ", body)  # ask buttons are not claims
    body = QUOTE_LINE.sub(" ", body)  # #4581: quoted user chat is not our claim
    body = HOWTO.sub(" ", body)  # #1646: test steps are instructions
    body = PLAN.sub(plan_residue, body)  # #4084/#4124: keep Plan results
    dangling = dangling_refs(text)  # #4673: on every path
    if dangling:
        return [] if break_glass(poster) else dangling
    if not TRIGGERS.search(body):
        # #2707: no trigger word, but listed entries are still checked.
        # Only the model hook and the trigger rules are skipped.
        bad = entry_problems(entries or [], poster)
        return [] if break_glass(poster) else bad
    if break_glass(poster):
        return []
    if entries is None:
        return ["states a result (e.g. %r) but has no 'Evidence:' or 'Sources:' part"
                % TRIGGERS.search(body).group(0)]
    if not entries:
        return ["'Evidence:'/'Sources:' part is empty"]
    bad = entry_problems(entries, poster)
    if bad:
        return bad
    hook = os.environ.get("CLAIM_GATE_HOOK") or os.path.join(HERE, "check-claims")  # B10b hook point
    if os.access(hook, os.X_OK):
        with tempfile.NamedTemporaryFile("w", suffix=".txt") as f:
            # #4462: the hook judges the same stripped body as the rules above
            # (not the raw post), then the Evidence part. The strips never run
            # on the raw post: HOWTO would cut an Evidence part after the steps.
            f.write(body + tail)
            f.flush()
            r = subprocess.run([hook, f.name], capture_output=True, text=True)
        if r.returncode:
            # #4650: keep every line of the reasons (cut per line in require)
            return ["check-claims refused: " + (r.stdout + r.stderr).strip()]
    return []


LINE_MAX = 300  # #4650: cut each reason line, never the block
EXAMPLE = (
    "A passing post (lesson 3944):\n"
    '  "first quoted line" (evidence 1)\n'
    '  "second quoted line" (evidence 2)\n'
    "  Evidence:\n"
    "  1. OWNER/REPO#N\n"
    "  2. path/to/file:LINE")
UNCLEAR_HINT = ("evidence says unclear: quote words that appear in the entry, "
                "or keep a command output that shows them (tools/keep-output)")


def _cut(line, n=LINE_MAX):
    """Cut a line at n chars on a word edge, with '...' when cut."""
    if len(line) <= n:
        return line
    head = line[:n - 3]
    if " " in head[n // 2:]:
        head = head.rsplit(" ", 1)[0]
    return head + "..."


def refusal_lines(probs):
    """Every reason, one per line, each line cut on its own."""
    return [_cut(ln) for p in probs for ln in p.splitlines() if ln.strip()]


def require(text, poster):
    """For posters: raise SystemExit(2) with the reasons if refused."""
    probs = check(text, poster)
    if not probs:
        return
    log("refused", poster=poster, n=len(probs),
        reasons=[x[:300] for x in probs[:3]])
    import sys
    lines = refusal_lines(probs)
    extra = [UNCLEAR_HINT] if any("unclear" in x for x in lines) else []
    print("refused by the evidence gate (#1607):\n  - "
          + "\n  - ".join(lines + extra) + "\n" + EXAMPLE
          + "\nAdd 'Evidence: ENTRY ...' (URL, OWNER/REPO#N,"
          " sha, path:line, or tools/keep-output file).", file=sys.stderr)
    raise SystemExit(2)
