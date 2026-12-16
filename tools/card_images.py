"""card_images: find and download the screenshots a user attached (#627).

The comms app commits each screenshot to a private repo under
images/ and puts a markdown link in the item or card text:
  ![picture](https://github.com/OWNER/REPO/blob/main/images/NAME.png?raw=true)
A link alone is useless to a reader without gh auth (RCA 0014): this
module turns links into local files that the Read tool can open.
Used by tools/secretary, tools/route-start and L2 (triage-issue-with-l1).

Only links whose owner is in `owners` are fetched: card text is
untrusted, so it must not make the router read other accounts' repos.
"""
import os
import re
import subprocess

LINK = re.compile(r"https://github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)/blob/"
                  r"[A-Za-z0-9_.-]+/images/([A-Za-z0-9_-]+\.(?:png|jpg|jpeg))")


def find(text, owners):
    """Unique (OWNER/REPO, NAME) pairs in text, in order of appearance.
    owners: lowercase owner logins that may be read; empty = none."""
    out = []
    for o, r, name in LINK.findall(text or ""):
        ref = (f"{o}/{r}", name)
        if o.lower() in owners and ref not in out:
            out.append(ref)
    return out


def owners_of(*repos):
    """Lowercase owner logins of OWNER/REPO strings (None/odd values skipped)."""
    return {r.split("/")[0].lower() for r in repos if r and "/" in r}


def fetch_command(repo, name):
    """The shell line a reader can run to get the file by hand."""
    return (f'gh api repos/{repo}/contents/images/{name}'
            ' -H "Accept: application/vnd.github.raw"')


def fetch(refs, dest, gh="gh"):
    """Download each (repo, name) into dest. gh: a command or argv list. Returns [(name, path or None)];
    None = the download failed. A file already there is reused."""
    os.makedirs(dest, mode=0o700, exist_ok=True)
    gh = gh if isinstance(gh, list) else [gh]
    res = []
    for repo, name in refs:
        path = os.path.join(dest, name)
        if os.path.getsize(path) if os.path.exists(path) else 0:
            res.append((name, path))
            continue
        try:
            r = subprocess.run([*gh, "api", f"repos/{repo}/contents/images/{name}",
                                "-H", "Accept: application/vnd.github.raw"],
                               capture_output=True, timeout=60)
            ok = r.returncode == 0 and bool(r.stdout)
        except (OSError, subprocess.SubprocessError):
            ok = False
        if ok:
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "wb") as f:
                f.write(r.stdout)
        res.append((name, path if ok else None))
    return res
