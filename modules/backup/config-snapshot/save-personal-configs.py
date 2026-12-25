#!/usr/bin/env python3
"""save-personal-configs.py -- snapshot your Claude Code configs into a GitHub repo.

Copies a fixed list of config files from your home folder into a local folder
(SNAPSHOT_LOCAL_ROOT, normally ~/<private repo>/server), scans everything under the
snapshot root for secrets and personal data, and if anything changed, commits
ONLY the snapshot folder to GitHub in one commit (via `gh api`; git not needed).

Usage:
  save-personal-configs.py --repo OWNER/REPO [--branch main] [--dry-run]
  (or set SNAPSHOT_REPO in the environment; SNAPSHOT_LOCAL_ROOT and
  SNAPSHOT_REPO_PATH likewise replace --local-root and --repo-path)

Copied (if present):   see MAP: ~/.claude/{settings.json,CLAUDE.md,
                       keybindings.json,skills/}, ~/.tmux.conf,
                       ~/.bashrc.d/personal.sh (not skills/synced: built-in)
Home path:             written as ~ in the copies (no username in the repo).
Names files (#238):    see PEOPLE_FILES, to people/ (secrets-only scan).
Never copied:          memory, chat history, logins/tokens (use an encrypted
                       backup for those).
Exit codes: 0 ok (committed or nothing changed), 2 usage, 3 scan blocked,
            4 GitHub error.
Master log (#2934, part of #1728): a real run (not --dry-run) ends with one line,
part jobs, subject save-personal-configs: job.done (level 1) on exit 0,
job.failed (level 2) otherwise. Best effort, exit code unchanged.
MASTER_LOG_CMD replaces tools/master-log (tests).
"""
import argparse, base64, hashlib, json, os, re, shutil, subprocess, sys, time

HOME = os.path.expanduser("~")
# home path -> path under the snapshot root (restore-personal-configs.py
# uses the same map in reverse). Files a module installs are NOT here
# (the module installer recreates them).
MAP = {
    ".claude/settings.json": "claude/settings.json",
    ".claude/CLAUDE.md": "claude/CLAUDE.md",
    ".claude/keybindings.json": "claude/keybindings.json",
    ".claude/skills": "claude/skills",
    ".tmux.conf": "tmux.conf",
    ".bashrc.d/personal.sh": "bashrc.d/personal.sh",
}
SOURCES = list(MAP)
# Downloaded by Claude Code itself (built-in skills; folder names hold account ids): skip.
SKIP_DIRS = {".claude/skills/synced"}
LOG = os.path.join(HOME, ".cache", "claude-setup", "config-snapshot.log")

# Secrets and personal data that must never be committed.
BLOCK = [
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"), "private key"),
    (re.compile(r"\bgh[pousr]_[A-Za-z0-9]{20,}"), "GitHub token"),
    (re.compile(r"\bsk-ant-[A-Za-z0-9_-]{10,}"), "Anthropic key"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "AWS key"),
    (re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b"), "email address"),
    (re.compile(r"\b(?!127\.|0\.0\.0\.0|203\.0\.113\.|198\.51\.100\.|192\.0\.2\.)"
                r"(?:\d{1,3}\.){3}\d{1,3}\b"), "IP address"),
]
ALLOW_EMAIL = re.compile(r"noreply@|@example\.(com|org|net)\b")


def log(msg):
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
    with open(LOG, "a") as f:
        f.write(line + "\n")
    print(msg)


def gh(method, path, body=None):
    cmd = [os.environ.get("GH_BIN", os.path.join(HOME, ".local/bin/gh")), "api", "-X", method, path]
    if body is not None:
        cmd += ["--input", "-"]
    r = subprocess.run(cmd, input=json.dumps(body) if body is not None else None,
                       capture_output=True, text=True)
    if r.returncode != 0:
        log(f"GitHub error: {method} {path}: {(r.stdout + r.stderr).strip()[:300]}")
        sys.exit(4)
    return json.loads(r.stdout) if r.stdout.strip() else {}


def blob_sha(data):  # same id git would give the file
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def copy_masked(src, dst):
    """Copy src to dst, writing your home path as ~ (rule 8: no username
    in the repo; seen 2026-12-07 in settings.json permission rules)."""
    with open(src, "rb") as f:
        data = f.read()
    home = HOME.rstrip("/").encode()
    if len(home) > 1:
        data = re.sub(re.escape(home) + rb"(?=/|\b)", b"~", data)
    with open(dst, "wb") as f:
        f.write(data)
    shutil.copystat(src, dst)


def copy_sources(root):
    """Mirror each MAP entry into root/<target>. A file removed at the
    source is removed from its target; nothing outside the targets is
    touched."""
    for rel, tgt in MAP.items():
        src, dst = os.path.join(HOME, rel), os.path.join(root, tgt)
        wanted = set()
        if os.path.isdir(src):
            for d, dirs, files in os.walk(src):
                dirs[:] = [x for x in dirs
                           if os.path.relpath(os.path.join(d, x), HOME) not in SKIP_DIRS]
                for fn in files:
                    s = os.path.join(d, fn)
                    r = os.path.relpath(s, src)
                    wanted.add(r)
                    os.makedirs(os.path.dirname(os.path.join(dst, r)), exist_ok=True)
                    copy_masked(s, os.path.join(dst, r))
            for d, _, files in os.walk(dst, topdown=False):
                for fn in files:
                    q = os.path.join(d, fn)
                    if os.path.relpath(q, dst) not in wanted:
                        os.remove(q)
                if d != dst and not os.listdir(d):
                    os.rmdir(d)
        elif os.path.isfile(src):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            copy_masked(src, dst)
        elif os.path.isfile(dst):
            os.remove(dst)
        elif os.path.isdir(dst):
            shutil.rmtree(dst)


def local_files(root):
    out = {}
    for r, _, files in os.walk(root):
        for fn in files:
            p = os.path.join(r, fn)
            with open(p, "rb") as f:
                out[os.path.relpath(p, root)] = f.read()
    return out


def load_denylist():
    """Private deny-list (provider, hostname, usernames, real IPs), one
    literal per line, whole words, case-insensitive. Same file as
    tools/scan-for-private-data.py; optional (missing = skipped)."""
    text = os.environ.get("PII_DENYLIST")
    if text is None:
        try:
            with open(os.path.join(HOME, ".config/claude-setup/pii-denylist.txt"),
                      encoding="utf-8") as f:
                text = f.read()
        except OSError:
            return []
    words = [w.strip() for w in text.splitlines()
             if w.strip() and not w.strip().startswith("#")]
    return [re.compile(r"(?<![A-Za-z0-9_])" + re.escape(w) + r"(?![A-Za-z0-9_])", re.I)
            for w in words]


SECRETS = {"private key", "GitHub token", "Anthropic key", "AWS key"}


def scan(files, secrets_only=False):
    """Hits for secrets and personal data. secrets_only: keys and tokens
    only (the private wiki may name this server's IPs and hosts, #69)."""
    hits = []
    deny = [] if secrets_only else load_denylist()
    for rel, data in files.items():
        text = data.decode("utf-8", "replace")
        for n, line in enumerate(text.splitlines(), 1):
            for k, rx in enumerate(deny, 1):
                if rx.search(line):
                    hits.append(f"{rel}:{n}: deny-list entry {k}")
            for rx, what in BLOCK:
                if secrets_only and what not in SECRETS:
                    continue
                m = rx.search(line)
                if m and not (what == "email address" and ALLOW_EMAIL.search(line)):
                    hits.append(f"{rel}:{n}: {what}")
    return hits


# #238: who-is-who lists for the comms app (VPN address = name).
# They hold names and private addresses, so they go to people/ with the
# secrets-only scan (like the private wiki), not to the scanned configs.
PEOPLE_FILES = "~/.config/claude-setup/comms-people.env:/etc/claude-setup/wg-people"


def people_files():
    """{basename: bytes} of the names files that exist (SNAPSHOT_PEOPLE_FILES
    replaces the list, colon-separated)."""
    out = {}
    for p in (os.environ.get("SNAPSHOT_PEOPLE_FILES") or PEOPLE_FILES).split(":"):
        p = os.path.expanduser(p.strip())
        if p and os.path.isfile(p):
            with open(p, "rb") as f:
                out[os.path.basename(p)] = f.read()
    return out


def commit_folder(repo, branch, repo_path, files, what):
    """Make the repo's REPO_PATH folder equal FILES (one commit, no force)."""
    head = gh("GET", f"repos/{repo}/git/ref/heads/{branch}")["object"]["sha"]
    base_tree = gh("GET", f"repos/{repo}/git/commits/{head}")["tree"]["sha"]
    remote = {}
    for e in gh("GET", f"repos/{repo}/git/trees/{base_tree}?recursive=1")["tree"]:
        pre = repo_path.rstrip("/") + "/"
        if e["type"] == "blob" and e["path"].startswith(pre):
            remote[e["path"][len(pre):]] = e["sha"]

    changes = []
    for rel, data in sorted(files.items()):
        if remote.get(rel) != blob_sha(data):
            b = gh("POST", f"repos/{repo}/git/blobs",
                   {"content": base64.b64encode(data).decode(), "encoding": "base64"})
            changes.append({"path": f"{repo_path}/{rel}", "mode": "100644", "type": "blob", "sha": b["sha"]})
    for rel in sorted(set(remote) - set(files)):
        changes.append({"path": f"{repo_path}/{rel}", "mode": "100644", "type": "blob", "sha": None})
    if not changes:
        log(f"{what}: no changes ({len(files)} files)")
        return

    tree = gh("POST", f"repos/{repo}/git/trees", {"base_tree": base_tree, "tree": changes})
    names = ", ".join(c["path"].split("/")[-1] + ("(-)" if c["sha"] is None else "") for c in changes)
    commit = gh("POST", f"repos/{repo}/git/commits",
                {"message": f"snapshot: {what} ({len(changes)} changed: {names[:200]})",
                 "tree": tree["sha"], "parents": [head]})
    gh("PATCH", f"repos/{repo}/git/refs/heads/{branch}", {"sha": commit["sha"]})  # no force
    log(f"{what}: committed {len(changes)} change(s): {commit['sha'][:12]} ({names[:200]})")


def master_log(rc):
    """#2934: one master-log line, best effort."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools", "master-log")
    kind, lvl = ("job.done", "1") if rc == 0 else ("job.failed", "2")
    try:
        subprocess.run([cmd, "add", "jobs", kind, lvl, "save-personal-configs",
                        "config snapshot exit %s" % rc], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001
        pass


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--repo", default=os.environ.get("SNAPSHOT_REPO"))
    ap.add_argument("--branch", default="main")
    ap.add_argument("--local-root", default=os.environ.get("SNAPSHOT_LOCAL_ROOT")
                    or os.path.join(HOME, "claude-setup", "personal", "server"),
                    help="local snapshot root; everything under it is committed")
    ap.add_argument("--repo-path", default=os.environ.get("SNAPSHOT_REPO_PATH") or "personal/server",
                    help="same folder, inside the repo")
    ap.add_argument("--dry-run", action="store_true", help="copy and scan, do not commit")
    a = ap.parse_args()
    if not a.repo and not a.dry_run:
        print("Need --repo OWNER/REPO (or SNAPSHOT_REPO).", file=sys.stderr)
        sys.exit(2)

    copy_sources(a.local_root)
    files = local_files(a.local_root)
    hits = scan(files)
    if hits:
        log("BLOCKED: possible secret/personal data, nothing committed:\n  " + "\n  ".join(hits))
        sys.exit(3)
    if a.dry_run:
        log(f"dry run: {len(files)} files copied and scanned clean")
        return

    commit_folder(a.repo, a.branch, a.repo_path, files, "personal configs")
    # Files sent from the device you connect from (send-client-configs.sh)
    # land in SNAPSHOT_CLIENT_ROOT; same scan, committed to client/.
    croot = os.environ.get("SNAPSHOT_CLIENT_ROOT")
    if croot and os.path.isdir(croot):
        cfiles = local_files(croot)
        chits = scan(cfiles)
        if chits:
            log("BLOCKED (client/): possible secret/personal data, not committed:\n  " + "\n  ".join(chits))
            sys.exit(3)
        commit_folder(a.repo, a.branch, "client", cfiles, "client configs")
    # Private wiki pages (#69): this server's state and open gaps.
    # Secrets are still blocked; IPs and names are allowed (private repo).
    wroot = os.environ.get("SNAPSHOT_WIKI_ROOT")
    if wroot and os.path.isdir(wroot):
        wfiles = local_files(wroot)
        whits = scan(wfiles, secrets_only=True)
        if whits:
            log("BLOCKED (wiki/): possible secret, not committed:\n  " + "\n  ".join(whits))
            sys.exit(3)
        commit_folder(a.repo, a.branch, "wiki", wfiles, "private wiki")
    pfiles = people_files()
    if pfiles:
        phits = scan(pfiles, secrets_only=True)
        if phits:
            log("BLOCKED (people/): possible secret, not committed:\n  " + "\n  ".join(phits))
            sys.exit(3)
        commit_folder(a.repo, a.branch, "people", pfiles, "names files")

def run_main():
    rc = 0
    try:
        main()
    except SystemExit as e:
        rc = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)
        raise
    except BaseException:
        rc = 1
        raise
    finally:
        if "--dry-run" not in sys.argv and "-h" not in sys.argv and "--help" not in sys.argv:
            master_log(rc)


if __name__ == "__main__":
    run_main()
