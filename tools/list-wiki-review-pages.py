#!/usr/bin/env python3
"""list-wiki-review-pages.py: pages for the nightly wiki review (#69 phase 4).

  python3 tools/list-wiki-review-pages.py [--all] [--since DATE] [--root DIR]

Default: wiki pages changed in git since midnight today. On Sunday (or
with --all): every page (the weekly full review). Prints one path per
line, then a review checklist for the role agent (facts, clarity,
secrets) and mechanical secret hits as "SECRET path:line: kind".
Exit 0 always; the agent reads the output.
"""
import datetime, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOC_IPS = ("192.0.2.", "198.51.100.", "203.0.113.", "127.0.0.1", "0.0.0.0")
PATTERNS = [
    ("token", re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16})\b")),
    ("private key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("ip", re.compile(r"\b(\d{1,3}(?:\.\d{1,3}){3})\b")),
    ("email", re.compile(r"\b[\w.+-]+@(?!example\.)[\w-]+\.[a-z]{2,}\b")),
]
CHECKLIST = """\
CHECKLIST (per page above):
1. Facts: each claim has a source (card, PR, doc URL, command output)? Does it match the code now?
2. Clarity: plain words, short, one point per section, jargon explained?
3. Secrets: no IPs, hostnames, usernames, tokens, personal data (see SECRET lines)?
Report each problem as: path: what is wrong: fix."""


def pages(root, since, everything):
    w = os.path.join(root, "wiki")
    if everything:
        out = []
        for d, _, fs in os.walk(w):
            out += [os.path.relpath(os.path.join(d, f), root) for f in fs if f.endswith(".md")]
        return sorted(out)
    r = subprocess.run(["git", "-C", root, "log", f"--since={since}", "--name-only",
                        "--pretty=format:", "--", "wiki"], capture_output=True, text=True)
    return sorted({p for p in r.stdout.split("\n") if p.endswith(".md") and os.path.exists(os.path.join(root, p))})


def secrets(root, rel):
    out = []
    for n, line in enumerate(open(os.path.join(root, rel), encoding="utf-8", errors="replace"), 1):
        for kind, rx in PATTERNS:
            for m in rx.finditer(line):
                if kind == "ip":
                    v = m.group(1)
                    if v.startswith(DOC_IPS) or any(int(x) > 255 for x in v.split(".")):
                        continue
                out.append(f"SECRET {rel}:{n}: {kind}")
    return out


def main(argv):
    root, since, everything = ROOT, datetime.date.today().isoformat(), False
    a = list(argv)
    while a:
        x = a.pop(0)
        if x == "--all": everything = True
        elif x == "--since" and a: since = a.pop(0)
        elif x == "--root" and a: root = a.pop(0)
        else:
            print(__doc__); return 2
    if datetime.date.today().weekday() == 6 and "--since" not in argv:
        everything = True
    ps = pages(root, since, everything)
    print(f"# {'all' if everything else 'changed since ' + since}: {len(ps)} pages")
    for p in ps: print(p)
    for p in ps:
        for s in secrets(root, p): print(s)
    print(CHECKLIST)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
