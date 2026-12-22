"""The harness image must hold every tool scenarios run (#2014).

Scans tests/harness for subprocess calls whose first list item is a
bare string (git, python3, bash ...). Each must be in the Containerfile
dnf line, or be in the base image already (BASE). A missing tool then
fails here, not only inside podman.
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
H = ROOT / "tests" / "harness"
BASE = {"bash", "sh"}      # in the almalinux base image
MUST = {"git", "python3"}  # named by the card (#2014)

cf = (H / "Containerfile").read_text()
m = re.search(r"dnf -y install ([^\\\n&]+)", cf)
installed = set(m.group(1).split()) if m else set()

used = set()
pat = re.compile(r"subprocess\.\w+\(\s*\[\s*['\"]([A-Za-z0-9_.+-]+)['\"]")
for f in H.rglob("*.py"):
    used |= set(pat.findall(f.read_text()))
used = {u for u in used if "/" not in u}

bad = sorted((used | MUST) - installed - BASE)
if bad:
    print("FAIL: Containerfile lacks: " + " ".join(bad))
    sys.exit(1)
print("PASS test_harness_containerfile_tools_2014 (%s)" % " ".join(sorted(used | MUST)))
