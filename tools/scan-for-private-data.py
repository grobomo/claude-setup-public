#!/usr/bin/env python3
"""scan-for-private-data: find secrets and personal data before they are published.

  tools/scan-for-private-data.py [ROOT]     scan every text file under ROOT
                                            (default: this repo)

Finds (plan: wiki/plans/pii-scan-ci.md):
- secrets: private keys, GitHub / Anthropic / AWS / Slack tokens
- email addresses (not example.*, noreply addresses, or the allow-list)
- IPv4 addresses outside documentation, loopback and private ranges
- every literal in the private deny-list (provider, hostname, username,
  real IPs ...), one per line, case-insensitive, whole words. From env PII_DENYLIST
  (CI secret) or ~/.config/claude-setup/pii-denylist.txt. Never in the repo.

- full GitHub issue / PR URLs in docs (*.md, wiki/, docs/) whose owner is
  not a placeholder (USER, OWNER, example ...): write #N instead. Needs no
  deny-list, so it fails locally too, not only in CI (#691). A reviewed
  third-party citation goes in the allow-list as the full URL.

Output never contains a found value: file, line, kind and a masked hint,
so CI logs do not leak what they catch.
Allow-list: ROOT/tools/scan-allowlist.txt, one literal per line, for
reviewed false positives ("# comments" allowed).
Exit: 0 clean, 1 findings, 2 usage or no deny-list where one is required
(env REQUIRE_DENYLIST=1, set in CI so a missing secret cannot pass).
"""
import ipaddress
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SKIP_DIRS = {".git", "__pycache__", "node_modules"}
MAX_BYTES = 2_000_000

SECRETS = [
    ("private key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("GitHub token", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{40,})")),
    ("Anthropic key", re.compile(r"\bsk-ant-[A-Za-z0-9_-]{20,}")),
    ("AWS key id", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("Slack token", re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}")),
]
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")
# Reserved names that never reach a real mailbox: RFC 2606 sec. 2 (TLDs .test, .example,
# .invalid, .localhost) and sec. 3 (example.com/.net/.org), plus subdomains of them
# (RFC 6761 sec. 6.5 for example.*). https://www.rfc-editor.org/rfc/rfc2606
# Anchored at the end, so example.com.evil.io and notexample.com still fail.
RESERVED = r"@(?:[A-Za-z0-9-]+\.)*(?:example\.(?:com|org|net)|[A-Za-z0-9-]+\.(?:test|example|invalid|localhost))$"
EMAIL_OK = re.compile(rf"({RESERVED}|noreply|^user@[A-Za-z0-9]+\.service$)", re.I)  # last: systemd unit
IPV4 = re.compile(r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])")
IP_OK = [ipaddress.ip_network(n) for n in (
    "192.0.2.0/24", "198.51.100.0/24", "203.0.113.0/24",  # documentation (RFC 5737)
    "198.18.0.0/15",  # benchmarking (RFC 2544), never routed
    "127.0.0.0/8", "0.0.0.0/32", "255.255.255.255/32",
    "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]


def load_list(text):
    return [l.strip() for l in text.splitlines() if l.strip() and not l.strip().startswith("#")]


def denylist():
    env = os.environ.get("PII_DENYLIST")
    if env is not None:
        return load_list(env)
    path = os.path.expanduser("~/.config/claude-setup/pii-denylist.txt")
    try:
        with open(path, encoding="utf-8") as f:
            return load_list(f.read())
    except OSError:
        return None


def deny_patterns(words):
    """Whole-word, case-insensitive regexes, so a short username does
    not match inside "carbon". Shared with tools/secretary (#2138)."""
    return [re.compile(r"(?<![A-Za-z0-9_])" + re.escape(d) + r"(?![A-Za-z0-9_])", re.I) for d in words]


def mask(s):
    return s[:3] + "..." if len(s) > 6 else "..."


# A GitHub `uses: OWNER/repo/...@ref` line must name the owner (no
# expressions allowed there, #205), so the deny-list skips that one
# token; the rest of the line is still checked.
USES_OWNER = re.compile(r"(\buses:\s*[\"']?)[A-Za-z0-9-]+/")


# github.com/OWNER/REPO/issues/N (or pull, discussions). Placeholders are fine.
ISSUE_URL = re.compile(r"github\.com/([A-Za-z0-9_.-]+)/[A-Za-z0-9_.-]+/(?:issues|pull|discussions)/\d+")
URL_OWNER_OK = re.compile(r"^(?:USER|OWNER|YOU|YOUR[-_A-Z]*|example[A-Za-z0-9_.-]*)$", re.I)


def is_doc(rel):
    return rel.endswith(".md") or rel.split(os.sep)[0] in ("wiki", "docs")


def scan_line(line, deny, allow, doc=False):
    found = []
    dline = USES_OWNER.sub(r"\1OWNER/", line)
    for n, rx in enumerate(deny, 1):
        if rx.search(dline):
            found.append(("deny-list", f"entry {n}"))
    for kind, rx in SECRETS:
        for m in rx.finditer(line):
            found.append((kind, mask(m.group(0))))
    if doc:
        for m in ISSUE_URL.finditer(line):
            if not URL_OWNER_OK.match(m.group(1)) and m.group(0) not in allow:
                found.append(("full issue URL", "use #N, not a full issue URL"))
    for m in EMAIL.finditer(line):
        e = m.group(0)
        if not EMAIL_OK.search(e) and e not in allow:
            found.append(("email", mask(e)))
    for m in IPV4.finditer(line):
        ip = m.group(0)
        try:
            a = ipaddress.ip_address(ip)
        except ValueError:
            continue  # e.g. a version number like 1.2.300.4
        if not any(a in n for n in IP_OK) and ip not in allow:
            found.append(("IPv4", mask(ip)))
    return found


def files(root):
    for d, dirs, names in os.walk(root):
        dirs[:] = sorted(x for x in dirs if x not in SKIP_DIRS)
        for n in sorted(names):
            p = os.path.join(d, n)
            if os.path.islink(p) or os.path.getsize(p) > MAX_BYTES:
                continue
            yield p


def main(argv):
    if argv and argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    root = os.path.abspath(argv[0]) if argv else os.path.dirname(HERE)
    if not os.path.isdir(root):  # a file would scan nothing and "pass"
        print("scan: not a directory: " + root + " (give the tree root)")
        return 2
    deny = denylist()
    if not deny:  # missing or empty: an empty CI secret must not pass silently
        if os.environ.get("REQUIRE_DENYLIST") == "1":
            print("scan: no deny-list (set PII_DENYLIST); refusing to pass")
            return 2
        print("scan: no deny-list file; generic checks only")
        deny = []
    # whole words only, so a short username does not match inside "carbon"
    deny = deny_patterns(deny)
    try:
        with open(os.path.join(root, "tools", "scan-allowlist.txt"), encoding="utf-8") as f:
            allow = set(load_list(f.read()))
    except OSError:
        allow = set()
    hits = 0
    for p in files(root):
        try:
            with open(p, encoding="utf-8") as f:
                lines = f.readlines()
        except (UnicodeDecodeError, OSError):
            continue  # binary or unreadable
        rel = os.path.relpath(p, root)
        for kind, hint in scan_line(rel, deny, allow):  # names leak too
            print(f"{rel}: path: {kind}: {hint}")
            hits += 1
        doc = is_doc(rel)
        for i, line in enumerate(lines, 1):
            for kind, hint in scan_line(line, deny, allow, doc):
                print(f"{rel}:{i}: {kind}: {hint}")
                hits += 1
    print(f"scan: {hits} finding(s), deny-list entries: {len(deny)}")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
