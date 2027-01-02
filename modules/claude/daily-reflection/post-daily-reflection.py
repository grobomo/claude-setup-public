#!/usr/bin/python3 -I
"""Post one day's reflection to GitHub (#206, plan step 4).

Usage: post-daily-reflection.py DIR OWNER/NAME#N
DIR holds facts.md, patterns.md, proposals.md (from
run-daily-reflection.py). For each "## N. TITLE" section of
proposals.md: one card in "Queued", for the manager to decide
(#584, decision 0069): no yes|no ask, no user question.
#325: each "- OVER:" line of DIR/scorecard.md (optional) becomes
a card in Queued too, for the manager.
Then one comment on the pinned issue OWNER/NAME#N: facts,
scorecard, patterns, links to the new cards, cost. Writes DIR/posted so a
second run posts nothing. #2112: a reply the claim gate refuses as
too many claims is posted in parts (halves, again if needed); each
posted part is in DIR/parts-posted, so a re-run posts only the rest. Exit 0 ok (or already posted), 2 error.
Plan: wiki/plans/daily-reflection.md
"""
import json, os, re, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import claim_gate  # noqa: E402
from atomic_write import write_atomic  # noqa: E402
BOARD = os.path.join(ROOT, "tools", "board")
SECRETARY = os.path.join(ROOT, "tools", "secretary")
DECIDE = ("Manager decides: accept (spec it, worker-ok) or reject "
          "(close with a decision record).")
MAX_CARDS = 3  # the Opus prompt asks for 1-3


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True,
                          timeout=120, **kw)


def split_proposals(text):
    """[(title, body)] for each '## N. TITLE' section."""
    parts = re.split(r"(?m)^## +\d+\.\s*(.+)$", text)
    out = []
    for i in range(1, len(parts) - 1, 2):
        body = parts[i + 1].strip().rstrip("-").strip()
        out.append((parts[i].strip(), body))
    return out[:MAX_CARDS]


def over_lines(text):
    """#325: the scorecard lines over their limit."""
    return re.findall(r"(?m)^- OVER: (.+)$", text)


def metric_key(title):
    """#3001: a scorecard title's text before its first digit."""
    return re.split(r"\d", title, 1)[0].strip()


def newest_open_same_key(title, runner):
    """#3001: number of the newest open board card whose title has the
    same metric key as TITLE (a "Reflection: scorecard: ..." title),
    else None. A failed board read -> None (file a card as before)."""
    key = metric_key(title)
    try:
        r = runner([BOARD, "cards-json"])
        rows = json.loads(r.stdout) if r.returncode == 0 else []
    except (ValueError, OSError, subprocess.SubprocessError):
        return None
    best = None
    for c in rows:
        t = (c.get("title") or "").removeprefix("Reflection: ")
        n = c.get("number")
        if (n and str(c.get("state") or "OPEN").upper() == "OPEN"
                and t.startswith("scorecard: ")
                and metric_key(t) == key):
            best = max(best or 0, n)
    return best


def first_line(text):
    """#3478: the first non-empty line of TEXT (a stderr), whole. A
    tail cut at a fixed length could start mid-path."""
    return next((x.strip() for x in (text or "").splitlines()
                 if x.strip()), "")


def gate_reason(text):
    """#4563: a stderr for a Not filed line. The evidence gate prints
    a header ending in ':' and the reasons on the lines after it; keep
    the header plus the first reason, whole (#3478 kept the header
    only). Any other stderr: its first line."""
    lines = [x.strip() for x in (text or "").splitlines() if x.strip()]
    if len(lines) > 1 and lines[0].endswith(":"):
        return f"{lines[0]} {lines[1].removeprefix('- ')}"
    return first_line(text)


def read(d, name):
    with open(os.path.join(d, name), encoding="utf-8") as f:
        return f.read().strip()


def cost(d):
    """Last costs.log line for this day, or ''."""
    p = os.path.join(os.path.dirname(os.path.abspath(d)), "costs.log")
    day = os.path.basename(os.path.abspath(d))
    try:
        lines = [x for x in open(p) if x.startswith(day)]
    except OSError:
        return ""
    return lines[-1].split(" ", 2)[2].strip() if lines else ""


FACTS_DONE = "facts-chunks-posted"  # one chunk number per line (#4077)
NOT_FACTS = {"comment.md", "posted", "cards.txt", "parts-posted",
             FACTS_DONE}


def fact_names(d, comment):
    """facts.md, scorecard.md (both go into the post whole) and every
    other fact file the comment names."""
    names = ["facts.md"] + [n for n in sorted(os.listdir(d))
                            if n not in NOT_FACTS and n != "facts.md"
                            and not n.startswith("comment-")
                            and os.path.isfile(os.path.join(d, n))
                            and (n == "scorecard.md" or n in comment)]
    return names


def bundle_line(names):
    return ("Evidence 1 is one kept file with: "
            + ", ".join(f"`{n}`" for n in names) + ".")


def keep_facts(d, day, comment, head=()):
    """#2089, #2127: the evidence gate (#1607) wants an 'Evidence:'
    part. Copy every fact file the post draws on (fact_names, plus the
    day's costs.log line) into ONE kept-output file, like
    tools/keep-output: the gate judges each claim against one entry
    alone (lesson 1950), so one entry must hold all the facts. HEAD
    lines go first; the reply copies them whole, so the gate passes
    them with no model call (#2101). -> [("bundle", path)] or []."""
    names = fact_names(d, comment)
    parts = list(head) + [bundle_line(names), ""]
    try:
        for n in names:
            with open(os.path.join(d, n), encoding="utf-8",
                      errors="replace") as f:
                parts += [f"$ cat {n}  (daily reflection {day})",
                          f.read(), ""]
        c = cost(d)
        if c:
            parts += [f"$ grep {day} costs.log", f"Cost: {c}", ""]
        kd = claim_gate.kept_dir()
        os.makedirs(kd, exist_ok=True)
        fd, path = tempfile.mkstemp(
            prefix=time.strftime("%Y%m%d-%H%M%S-"), suffix=".txt", dir=kd)
        with os.fdopen(fd, "w", encoding="utf-8") as f:  # plain-write: one-shot kept copy
            f.write("\n".join(parts) + "\nexit: 0\n")
    except OSError:
        return []
    return [(bundle_line(names), path)] + wiki_cites(comment)


# #4101, RCA 0051: a quote from a wiki page (e.g. an RCA) is cited as
# its repo-relative path:line on main; the bundle holds only DIR files.
WIKI_CITE = re.compile(r"(?<![\w./-])(wiki/[\w./-]+\.md:\d+)(?!\d)")


def wiki_cites(comment):
    """Each wiki/PATH.md:LINE the comment names that exists (the gate's
    own check) -> [(cite, cite)], in order, no repeats."""
    out = []
    for c in dict.fromkeys(WIKI_CITE.findall(comment)):
        if claim_gate.entry_problem(c) is None:
            out.append((c, c))
    return out


# #4333: the writer cites a kept RCA as "(evidence 1: rca/F.md line 7)"
# but the bundle holds no rca lines. If line L of the day copy
# DIR/rca/F is the same text as line L of wiki/rca/F on main, cite the
# main file instead: wiki_cites then adds it to Evidence.
RCA_CITE = re.compile(r"\(evidence (\d+): rca/([\w.-]+\.md) line (\d+)\)")


def _line(path, n):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for i, t in enumerate(f, 1):
                if i == n:
                    return t.strip()
    except OSError:
        pass
    return ""


def rewrite_rca_cites(d, text):
    """'(evidence N: rca/F line L)' -> '(evidence N: wiki/rca/F:L)' when
    the line matches main; any other cite stays as written."""
    def fix(m):
        n, f, ln = m.group(1), m.group(2), int(m.group(3))
        day = _line(os.path.join(d, "rca", f), ln)
        if day and day == _line(os.path.join(ROOT, "wiki", "rca", f), ln):
            return f"(evidence {n}: wiki/rca/{f}:{ln})"
        return m.group(0)
    return RCA_CITE.sub(fix, text)


# #4340: the gate's code pass for a path:line entry is the #4133 form
# 'PATH:LINE says: "TEXT" (evidence J)' (tools/check-claims says_ok,
# J = the entry's number); "(evidence 1: wiki/rca/F:L)" always went to
# the model. So once the Evidence list is known, a line that is only a
# quote plus that tag takes the says form, and any other such tag
# becomes "(evidence J)". The gate still checks TEXT against line L.
WIKI_TAG = re.compile(r"\(evidence \d+: (wiki/[\w./-]+\.md:\d+)\)")
QUOTE_LINE = re.compile(
    r'(?P<b>\s*(?:[-*+]\s+)?)["\u201c]?(?P<t>[^"\u201c\u201d\n]+?)'
    r'["\u201d]?\s*\(evidence \d+: (?P<c>wiki/[\w./-]+\.md:\d+)\)'
    r'\s*\.?\s*')


def number_wiki_tags(text, kept):
    """See above; a tag whose cite is not in KEPT stays as written."""
    pos = {p: i for i, (_, p) in enumerate(kept, 1)}
    out = []
    for line in text.split("\n"):
        m = QUOTE_LINE.fullmatch(line)
        if m and m.group("c") in pos:
            line = (f'{m.group("b")}{m.group("c")} says: '
                    f'"{m.group("t").strip()}" (evidence {pos[m.group("c")]})')
        else:
            line = WIKI_TAG.sub(
                lambda t: f"(evidence {pos[t.group(1)]})"
                if t.group(1) in pos else t.group(0), line)
        out.append(line)
    return "\n".join(out)


def evidence_part(kept):
    """Comment tail: what the entry holds (a whole-line copy of the
    bundle's first line, so no model call), then the gate's list."""
    if not kept:
        return ""
    return ("\n" + kept[0][0] + "\n\nEvidence:\n"
            + "".join(f"{i}. {p}\n" for i, (_, p) in enumerate(kept, 1)))


DOUBT = re.compile(r"evidence says (?:no|unclear):")  # tools/check-claims


HIDE = "would hide the open question"
MARK = re.compile(r"<!--\s*ask:[^>]*-->")


FILED = " (already filed)"  # #2098


def open_marker(target, runner):
    """#786, #850: the ask marker of the open question on TARGET, or ''.
    First the secretary outbox (what `say` checks: an ask not yet
    relayed to GitHub is not in the comments); GitHub as fallback."""
    r = runner([SECRETARY, "open-ask", target])
    found = MARK.findall(r.stdout or "") if r.returncode == 0 else []
    if found:
        return found[-1]
    repo, n = target.split("#")
    r = runner(["gh", "issue", "view", n, "-R", repo, "--json",
                "comments"])
    try:
        bodies = [c.get("body", "") for c in
                  json.loads(r.stdout)["comments"]]
    except (ValueError, KeyError, TypeError):
        return ""
    for b in reversed(bodies):
        found = MARK.findall(b)
        if found:
            return found[-1]
    return ""


SPLIT = "split the reply"  # tools/check-claims, MAX_CLAIMS (#2112)
PARTS = "parts-posted"  # one posted part key per line (#2112)


def posted_parts(d):
    try:
        return set(open(os.path.join(d, PARTS)).read().split())
    except OSError:
        return set()


def halves(sections):
    """#2112: two smaller part bodies, or None when it cannot shrink.
    Several sections: split the list; one: split its paragraphs."""
    if len(sections) > 1:
        h = (len(sections) + 1) // 2
        return sections[:h], sections[h:]
    paras = re.split(r"\n\s*\n", sections[0].strip())
    if len(paras) < 2:
        return None
    h = (len(paras) + 1) // 2
    return ["\n\n".join(paras[:h])], ["\n\n".join(paras[h:])]


def post_part(d, day, target, key, sections, st, runner):
    """#2112: post SECTIONS as one comment; on "split the reply" post
    two halves (keys KEY+'a', KEY+'b'). Posted keys are in DIR/PARTS,
    so a re-run posts only the missing parts. -> True when all done."""
    if (key or "all") in st["done"]:
        return True
    started = any(k.startswith(key) and k != "all" and len(k) > len(key)
                  for k in st["done"])
    if not started:
        r = say_part(d, day, target, key, sections, st, runner)
        if r.returncode == 0:
            with open(os.path.join(d, PARTS), "a") as f:
                f.write((key or "all") + "\n")
            st["done"].add(key or "all")
            return True
        two = halves(sections) if SPLIT in r.stderr else None
        if not two:
            alert_refused(d, day, target, key, r, st, runner)
            return False
    else:
        two = halves(sections)
    ok = True
    for k, part in zip("ab", two):
        ok = post_part(d, day, target, key + k, part, st, runner) and ok
    return ok


def alert_refused(d, day, target, key, r, st, runner):
    path = comment_path(d, key)
    print(f"error: say: {r.stderr.strip()[-700:]}", file=sys.stderr)
    # #629: a refused say was only in the journal; nobody saw it.
    runner([SECRETARY, "add-local", "alert",
            f"daily reflection {day}: post refused"[:200],
            f"The reflection comment for {day} was not posted "
            f"on {target}: {r.stderr.strip()[-700:]}\nThe text "
            f"is in {path}."
            + ("\nRemoved Evidence lines: " + "; ".join(st["dropped"])
               if st["dropped"] else "")])


def comment_path(d, key):
    return os.path.join(d, f"comment-{key}.md" if key else "comment.md")


def fix_evidence_cites(text):
    """#2453: the gate refuses a claim citing an Evidence entry that
    is not in the list. The post has few entries (one bundle), so any
    '(evidence N' with N above the entry count becomes '(evidence 1'
    (a safety net for drafts written with the old prompt). Logs how
    many it changed."""
    tail = text.rpartition("\nEvidence:\n")[2]
    n = len(re.findall(r"(?m)^\d+\. ", tail))
    if not n:
        return text
    hits = []

    def fix(m):
        if int(m.group(1)) <= n:
            return m.group(0)
        hits.append(m.group(1))
        return "(evidence 1"
    text = re.sub(r"\(evidence (\d+)(?!\d)", fix, text)
    if hits:
        print(f"rewrote {len(hits)} stray evidence number(s) to 1 "
              f"(only {n} entr{'y' if n == 1 else 'ies'})",
              file=sys.stderr)
    return text


def say_part(d, day, target, key, sections, st, runner):
    """One `secretary say` with the #2089 evidence drop and the #786
    open-ask retry. -> the last CompletedProcess."""
    head = f"# Daily reflection {day}" + (f" (part {key})" if key else "")
    comment = head + "\n\n" + "\n\n".join(sections) + "\n"
    path = comment_path(d, key)
    comment = rewrite_rca_cites(d, comment)
    kept = keep_facts(d, day, comment)
    comment = number_wiki_tags(comment, kept) + evidence_part(kept)
    comment = fix_evidence_cites(comment)
    with open(path, "w", encoding="utf-8") as f:
        f.write(comment)
    r = runner([SECRETARY, "say", target, "-F", path])
    if r.returncode != 0 and "evidence gate" in r.stderr:
        # #2089/#2120: drop an Evidence entry only when the gate refused
        # its FORM. One named on an "evidence says no|unclear" line is
        # kept: dropping it breaks the other claims it supports.
        # #2127: check-claims lines are "refused: evidence says no: ..."
        # inside the claim_gate "- check-claims refused: ..." line.
        doubted = " ".join(x for x in r.stderr.splitlines()
                           if DOUBT.search(x))
        # #3643: "drop the words after A (found 'B')" names the bad
        # entry B; A is only the entry before it. With a "found", drop
        # B alone.
        found = re.findall(r"found '([^']+)'", r.stderr)
        keep_lines, dropped = [], []
        for ln in open(path, encoding="utf-8").readlines():
            m = re.match(r"\d+\. (\S+)$", ln.strip())
            if (m and m.group(1) in (found or r.stderr)
                    and m.group(1) not in doubted):
                dropped.append(ln.strip())
            else:
                keep_lines.append(ln)
        if dropped:
            st["dropped"] += dropped
            write_atomic(path, "".join(keep_lines))
            r = runner([SECRETARY, "say", target, "-F", path])
    r = retry_open_ask(r, target, path, runner)
    if (r.returncode != 0 and "evidence gate" in r.stderr
            and SPLIT not in r.stderr):
        r = facts_only(d, day, target, key, path, r, st, runner)
    return r


def retry_open_ask(r, target, path, runner):
    """#786: say `r` was refused for an open ask (e.g. QA "How to
    test") on the log issue: repeat its marker as the last line of
    `path` and say once more (secretary's advice). #2132: one helper,
    so every say path (prose and facts-only) gets it. -> r or the
    retry's result."""
    # #2132: secretary wraps at 38 columns ("would hide the\nopen
    # question"), so match with the whitespace folded.
    if r.returncode == 0 or HIDE not in " ".join(r.stderr.split()):
        return r
    m = open_marker(target, runner)
    if not m:  # #850: was silent
        print(f"no open ask marker found on {target} (outbox, "
              "GitHub); not retrying", file=sys.stderr)
        return r
    with open(path, "a", encoding="utf-8") as f:
        f.write(f"\n{m}\n")
    return runner([SECRETARY, "say", target, "-F", path])


def claim_limit():
    """#4077: MAX_CLAIMS of tools/check-claims (one source)."""
    import importlib.machinery
    import importlib.util
    loader = importlib.machinery.SourceFileLoader(
        "check_claims_limit", os.path.join(ROOT, "tools", "check-claims"))
    mod = importlib.util.module_from_spec(
        importlib.util.spec_from_loader(loader.name, loader))
    loader.exec_module(mod)
    return mod.MAX_CLAIMS


def facts_only(d, day, target, key, path, refused, st, runner):
    """#2120: a part the gate still refuses for its claims is posted as
    facts only: facts.md as whole lines (the gate checks those without
    a model, #2101) plus one line naming the file with the refused
    prose. #2127: that line and the refusal are the first lines of the
    kept bundle, so the line is a whole-line copy too. The #629 alert
    keeps the refused text. -> a CompletedProcess; when the fallback is
    refused too, one whose stderr holds both reasons."""
    head = f"# Daily reflection {day}" + (f" (part {key})" if key else "")
    intro = ("Facts only: the claim gate refused the prose of this "
             f"part. It is in `{path}`.")
    kept = keep_facts(d, day, "", head=[
        intro, "", "$ secretary say (refused)",
        refused.stderr.strip(), f"exit: {refused.returncode}", ""])
    # #2406: a code fence marker is no fact (and under 20 chars)
    lines = [x.strip() for x in read(d, "facts.md").splitlines()
             if x.strip() and not x.strip().startswith("```")]
    # #2453: part a already posted the day's facts; part b posts only
    # its intro line, not the same facts again.
    if st.get("facts_posted"):
        lines = []
    # #4077: the gate allows MAX_CLAIMS claims a post and the intro is
    # one, so a long list goes out in chunks. The limit is read from
    # tools/check-claims, never copied. Chunks already posted are in
    # FACTS_DONE, so a re-run after a refused chunk posts only the rest.
    per = max(1, claim_limit() - 1)
    chunks = [lines[i:i + per] for i in range(0, len(lines), per)] or [[]]
    total = len(chunks)
    done_path = os.path.join(d, FACTS_DONE)
    done = set(open(done_path).read().split()) if os.path.exists(
        done_path) else set()
    r = None
    for n, chunk in enumerate(chunks, 1):
        if str(n) in done and not st.get("facts_posted"):
            continue
        h = head if n == 1 else f"{head} (facts part {n} of {total})"
        body = (h + "\n\n" + intro + " (evidence 1)\n\n"
                + "".join(f"- {x} (evidence 1)\n" for x in chunk)
                + evidence_part(kept))
        sfx = "" if total == 1 else f"-{n}"
        fb = comment_path(d, (key + "-facts" if key else "facts-only")
                          + sfx)
        write_atomic(fb, body)
        r = retry_open_ask(runner([SECRETARY, "say", target, "-F", fb]),
                           target, fb, runner)
        if r.returncode != 0:
            # #2127: was `return refused`; the fallback's reason was lost.
            why = r.stderr.strip()
            print(f"error: facts-only fallback refused too: "
                  f"{why[-300:]}", file=sys.stderr)
            return subprocess.CompletedProcess(
                r.args if hasattr(r, "args") else [], r.returncode, "",
                f"prose: {refused.stderr.strip()[-300:]}\n"
                f"facts-only fallback ({fb}): {why[-300:]}")
        with open(done_path, "a") as f:
            f.write(f"{n}\n")
    st["facts_posted"] = True
    runner([SECRETARY, "add-local", "alert",
            f"daily reflection {day}: posted facts only"[:200],
            f"The gate refused the prose of part '{key or 'all'}' on "
            f"{target}; the facts were posted instead. Refused: "
            f"{refused.stderr.strip()[-600:]}\nThe prose is in {path}."
            + ("\nRemoved Evidence lines: " + "; ".join(st["dropped"])
               if st["dropped"] else "")])
    return r


def main(argv, runner=run):
    if len(argv) != 2 or not re.fullmatch(r"[\w.-]+/[\w.-]+#\d+",
                                          argv[1]):
        print(__doc__.splitlines()[2], file=sys.stderr)
        return 2
    d, target = argv
    if not os.path.isdir(d):  # run skipped (STOP-ALL, usage pace #783)
        print(f"{d}: no reflection today (run skipped); nothing to post")
        return 0
    mark = os.path.join(d, "posted")
    if os.path.exists(mark):
        print(f"{d}: already posted")
        return 0
    try:
        facts, pat, pro = (read(d, n) for n in
                           ("facts.md", "patterns.md", "proposals.md"))
    except OSError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    try:
        score = read(d, "scorecard.md")
    except OSError:
        score = ""
    day = os.path.basename(os.path.abspath(d))
    made = os.path.join(d, "cards.txt")  # survives a failed say
    cards = open(made).read().splitlines() \
        if os.path.exists(made) else []
    todo = [(t, "Queued", f"From the daily reflection {day}."
             f"\n\n{b}\n\n{DECIDE}\n")
            for t, b in split_proposals(pro)]
    todo += [("scorecard: " + x, "Queued", f"From the daily reflection "
              f"{day}, manager scorecard (#325):\n\n{x}\n\nFind why "
              "it went over the limit and fix the cause.\n")
             for x in over_lines(score)]
    not_filed = []  # #2098: other board errors; posted, then alerted
    for title, column, text in todo:
        if any(x.removesuffix(FILED).endswith(" " + title)
               for x in cards):
            continue
        if title.startswith("scorecard: "):
            old = newest_open_same_key(title, runner)
            if old:  # #3001: one open card per metric, not one a day
                line = f"{day}: {title.removeprefix('scorecard: ')}"
                body = (f"Daily reflection {day}, same metric again "
                        f"(#325):\n\n- OVER: {line}\n")
                repo = target.split("#")[0]
                kept = keep_facts(d, day, body)
                body += evidence_part(kept)
                if kept:  # #3478: the card this note is about
                    body += f"{len(kept) + 1}. {repo}#{old}\n"
                path = comment_path(d, f"card{old}")
                write_atomic(path, fix_evidence_cites(body))
                r = runner([SECRETARY, "say", f"{repo}#{old}", "-F", path])
                if r.returncode == 0:
                    cards.append(f"- #{old} {title} (posted on the open card)")
                    with open(made, "a") as f:
                        f.write(cards[-1] + "\n")
                else:
                    not_filed.append(f"- {title}: "
                                     f"{gate_reason(r.stderr)}")
                continue
        r = runner([BOARD, "add", column,
                    f"Reflection: {title}"[:120], text])
        m = re.search(r": #(\d+) ", r.stdout)
        tw = re.search(r"#(\d+) looks like a twin",
                       (r.stderr or "") + (r.stdout or ""))
        if r.returncode != 0 and tw:
            # #2098: the twin check is right; do not die on it.
            cards.append(f"- #{tw.group(1)} {title}{FILED}")
        elif r.returncode != 0 or not m:
            print(f"error: board add: {(r.stderr or '').strip()[-200:]}",
                  file=sys.stderr)
            not_filed.append(f"- {title}: "
                             f"{gate_reason(r.stderr)}")
            continue
        else:
            cards.append(f"- #{m.group(1)} {title}")
        with open(made, "a") as f:
            f.write(cards[-1] + "\n")
    c = cost(d)
    try:  # #3936: the six retro questions (optional file)
        retro = read(d, "retro.md")
    except OSError:
        retro = ""
    try:  # #4994: the user-themes table (optional file)
        themes = read(d, "themes.md")
    except OSError:
        themes = ""
    sections = [facts + (f"\n\n{score}" if score else ""), pat]
    sections += [retro] if retro.strip() else []
    sections += [themes] if themes.strip() else []
    sections += [
                "## Cards (for the manager)\n\n"
                + ("\n".join(cards) or "None today.")
                + ("\n\nNot filed:\n" + "\n".join(not_filed)
                   if not_filed else "")
                + (f"\n\nCost: {c}" if c else "")]
    st = {"dropped": [], "done": posted_parts(d)}
    if not post_part(d, day, target, "", sections, st, runner):
        return 2
    dropped = st["dropped"]
    with open(mark, "w") as f:
        f.write("\n".join(cards) + "\n")
    try:  # all parts posted: DIR/posted is the done mark now
        os.remove(os.path.join(d, PARTS))
    except OSError:
        pass
    if not_filed:
        runner([SECRETARY, "add-local", "alert",
                f"daily reflection {day}: cards not filed"[:200],
                "board add refused these proposals (comment posted "
                f"on {target}; a re-run retries them):\n"
                + "\n".join(not_filed)])
    if dropped:
        runner([SECRETARY, "add-local", "alert",
                f"daily reflection {day}: evidence lines removed"[:200],
                f"The gate refused these Evidence lines; the comment on "
                f"{target} was posted without them:\n"
                + "\n".join(dropped)])
    print(f"{d}: posted {len(cards)} card(s) + comment on {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
