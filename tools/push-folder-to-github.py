#!/usr/bin/env python3
"""Commit a local folder to a GitHub branch in ONE commit via the Git Data API
(no git needed). Usage: push-folder-to-github.py OWNER/REPO BRANCH SRC_DIR MESSAGE [EXCLUDE...]
Files are listed by walking SRC_DIR; EXCLUDE are fnmatch patterns on relative paths.
The new tree REPLACES the branch's tree (files not in SRC_DIR are removed)."""
import base64, fnmatch, json, os, shutil, subprocess, sys

GH = shutil.which("gh") or sys.exit("gh (GitHub CLI) not found")

def api(method, path, body=None):
    cmd = [GH, "api", "-X", method, path]
    if body is not None:
        cmd += ["--input", "-"]
    r = subprocess.run(cmd, input=json.dumps(body) if body is not None else None,
                       capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"API error {method} {path}: {r.stdout} {r.stderr}")
    return json.loads(r.stdout) if r.stdout.strip() else {}

if len(sys.argv) < 5:
    sys.exit(__doc__)
repo, branch, src, msg, *excl = sys.argv[1:]
files = []
for root, dirs, names in os.walk(src):
    dirs[:] = [d for d in dirs if d != ".git"]
    for n in names:
        full = os.path.join(root, n)
        rel = os.path.relpath(full, src)
        if any(fnmatch.fnmatch(rel, p) or fnmatch.fnmatch(n, p) for p in excl):
            continue
        files.append((rel, full))
files.sort()

head = api("GET", f"repos/{repo}/git/ref/heads/{branch}")["object"]["sha"]
tree = []
for rel, full in files:
    with open(full, "rb") as f:
        blob = api("POST", f"repos/{repo}/git/blobs",
                   {"content": base64.b64encode(f.read()).decode(), "encoding": "base64"})
    mode = "100755" if os.access(full, os.X_OK) else "100644"
    tree.append({"path": rel, "mode": mode, "type": "blob", "sha": blob["sha"]})
    print(f"{mode} {rel}")
t = api("POST", f"repos/{repo}/git/trees", {"tree": tree})
c = api("POST", f"repos/{repo}/git/commits", {"message": msg, "tree": t["sha"], "parents": [head]})
api("PATCH", f"repos/{repo}/git/refs/heads/{branch}", {"sha": c["sha"]})
print(f"committed {len(files)} files: {c['sha']}")
