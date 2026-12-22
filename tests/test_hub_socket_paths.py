"""Every unit/draft under modules/ that names a hub socket must name the
path the hub unit listens on (#2073). %t = /run, %S = /var/lib.
Run: python3 -I tests/test_hub_socket_paths.py [ROOT]"""
import os, re, sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MODS = os.path.join(ROOT, "modules")
SPEC = {"%t": "/run", "%S": "/var/lib"}
# HUB_SOCK[ET]=PATH  or  --socket PATH / --sock PATH, only when PATH ends in hub.sock
PAT = re.compile(r"(?:\bHUB_SOCK(?:ET)?=|--sock(?:et)?[ =])(\S+hub\.sock)\b")


def expand(p):
    for k, v in SPEC.items():
        p = p.replace(k, v)
    return p


def refs(path):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for n, line in enumerate(f, 1):
            if line.lstrip().startswith("#"):
                continue
            for m in PAT.finditer(line):
                out.append((n, expand(m.group(1))))
    return out


hub_unit = os.path.join(MODS, "hub", "claude-hub.service")
want = {p for _, p in refs(hub_unit)}
fails = 0
if len(want) != 1:
    print("FAIL: hub unit names %d socket paths: %s" % (len(want), sorted(want)))
    sys.exit(1)
want = want.pop()
print("hub unit listens on", want)
seen = 0
for d, _, files in os.walk(MODS):
    for fn in sorted(files):
        if not (fn.endswith(".service") or ".service." in fn or fn.endswith(".draft")):
            continue
        p = os.path.join(d, fn)
        for n, got in refs(p):
            seen += 1
            rel = os.path.relpath(p, ROOT)
            if got != want:
                print("FAIL: %s:%d names %s, hub listens on %s" % (rel, n, got, want))
                fails += 1
            else:
                print("ok: %s:%d" % (rel, n))
if seen < 4:
    print("FAIL: only %d references found; the scan is broken" % seen)
    fails += 1
# The default in client_env.py must match too.
ce = open(os.path.join(MODS, "hub", "client_env.py"), encoding="utf-8").read()
m = re.search(r'DEFAULT_SOCKET\s*=\s*"([^"]+)"', ce)
if not m or m.group(1) != want:
    print("FAIL: client_env.DEFAULT_SOCKET is %s, hub listens on %s" % (m and m.group(1), want))
    fails += 1
else:
    print("ok: client_env.py DEFAULT_SOCKET")
print("PASS" if not fails else "FAIL: %d" % fails)
sys.exit(1 if fails else 0)
