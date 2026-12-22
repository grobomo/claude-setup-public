"""Deadman alert channels (#1784, plan rebuild-phase-2 step 3).

One interface: Channel.send(kind, text, key) returns normally on success and
raises on failure. kind is "alert" or "recovered"; key names the outage, so a
repeated send of the same message is harmless. Only the file backend exists
here (a directory of files: tests, and a last-resort local record). The
ntfy and GitHub backends (step 3b, #1993) plug into parse_channels().

Spec string (env DEADMAN_CHANNELS): comma separated entries:
  file:DIR
  ntfy:TOPIC_FILE              (base URL: env DEADMAN_NTFY_URL, default https://ntfy.sh)
  github:TOKEN_FILE:OWNER/REPO (base URL: env DEADMAN_GITHUB_API, default https://api.github.com)
Secret files are read at send time and must be regular files (no symlink), owned
by the running user, mode 0600 or stricter. The secret never goes into an error.
"""
import json
import os
import re
import urllib.error
import urllib.parse
import urllib.request

TIMEOUT = 10  # seconds per HTTP call


def write_atomic(path, text):
    """Temp file, fsync, rename: a reader never sees half a file."""
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


class Channel:
    name = "channel"

    def send(self, kind, text, key):
        raise NotImplementedError


class FileChannel(Channel):
    """Writes DIR/KIND-KEY.txt (temp file then rename). Same key twice: same file."""

    def __init__(self, directory):
        self.dir = directory
        self.name = "file:" + directory

    def send(self, kind, text, key):
        os.makedirs(self.dir, exist_ok=True)
        path = os.path.join(self.dir, "%s-%s.txt" % (kind, key))
        write_atomic(path, text + "\n")


def read_secret(path):
    """Read a one-line secret file; refuse a symlink, a foreign owner or group/other access."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    except OSError as e:
        raise RuntimeError("secret file %s: cannot open (%s)" % (path, e.strerror)) from None
    with os.fdopen(fd) as f:
        st = os.fstat(f.fileno())
        if not os.path.isfile(path) or (st.st_mode & 0o170000) != 0o100000:
            raise RuntimeError("secret file %s: not a regular file" % path)
        if st.st_uid != os.geteuid():
            raise RuntimeError("secret file %s: not owned by the running user" % path)
        if st.st_mode & 0o077:
            raise RuntimeError("secret file %s: readable by group/other (need mode 0600)" % path)
        value = f.read().strip()
    if not value:
        raise RuntimeError("secret file %s: empty" % path)
    return value


def http(method, url, headers, body, secret):
    """One HTTP call; returns parsed JSON (or None). Errors never carry the secret."""
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
            raw = r.read()
    except urllib.error.HTTPError as e:
        raise RuntimeError("%s %s: HTTP %d" % (method, urllib.parse.urlsplit(url).path.replace(secret, "***"), e.code)) from None
    except Exception as e:  # noqa: BLE001
        msg = str(getattr(e, "reason", e)).replace(secret, "***")
        raise RuntimeError("%s %s: %s" % (method, urllib.parse.urlsplit(url).netloc, msg)) from None
    return json.loads(raw) if raw.strip() else None


class NtfyChannel(Channel):
    """POST the text to BASE/TOPIC. Headers per the ntfy publish docs: Title, Priority."""

    def __init__(self, topic_file):
        self.topic_file = topic_file
        self.name = "ntfy:" + topic_file

    def send(self, kind, text, key):
        topic = read_secret(self.topic_file)
        base = os.environ.get("DEADMAN_NTFY_URL", "https://ntfy.sh").rstrip("/")
        url = base + "/" + urllib.parse.quote(topic, safe="")
        headers = {"Title": "deadman " + kind, "Priority": "high" if kind == "alert" else "default"}
        http("POST", url, headers, text.encode("utf-8"), topic)


class GithubChannel(Channel):
    """One open issue per key (marked in the body); recovered comments and closes it."""

    def __init__(self, token_file, repo):
        self.token_file = token_file
        self.repo = repo
        self.name = "github:%s:%s" % (token_file, repo)

    def _find(self, api, hdr, marker, token):
        for page in range(1, 6):
            url = "%s/repos/%s/issues?state=open&per_page=100&page=%d" % (api, self.repo, page)
            items = http("GET", url, hdr, None, token) or []
            for it in items:
                if "pull_request" not in it and marker in (it.get("body") or ""):
                    return it["number"]
            if len(items) < 100:
                break
        return None

    def send(self, kind, text, key):
        token = read_secret(self.token_file)
        api = os.environ.get("DEADMAN_GITHUB_API", "https://api.github.com").rstrip("/")
        hdr = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
               "Content-Type": "application/json", "User-Agent": "deadman"}
        marker = "<!-- deadman-key:%s -->" % key
        num = self._find(api, hdr, marker, token)
        base = "%s/repos/%s/issues" % (api, self.repo)

        def post(method, url, obj):
            http(method, url, hdr, json.dumps(obj).encode(), token)
        if kind == "alert":
            if num is None:
                title = (text.splitlines() or ["deadman alert"])[0][:120]
                post("POST", base, {"title": title, "body": text + "\n\n" + marker})
        elif num is not None:
            post("POST", "%s/%d/comments" % (base, num), {"body": text})
            post("PATCH", "%s/%d" % (base, num), {"state": "closed"})


def parse_channels(spec):
    out = []
    for part in (spec or "").split(","):
        part = part.strip()
        if not part:
            continue
        scheme, _, arg = part.partition(":")
        if scheme == "file" and arg:
            out.append(FileChannel(arg))
        elif scheme == "ntfy" and arg:
            out.append(NtfyChannel(arg))
        elif scheme == "github":
            path, _, repo = arg.rpartition(":")
            if not path or not re.fullmatch(r"[\w.-]+/[\w.-]+", repo):
                raise ValueError("bad github channel %r (want github:TOKEN_FILE:OWNER/REPO)" % part)
            out.append(GithubChannel(path, repo))
        else:
            raise ValueError("unknown channel %r" % part)
    return out


def deliver(channels, kind, text, key, only=None):
    """Send on every channel (or only the names in `only`); one failure never
    stops the others. Returns {name: error text or None}."""
    result = {}
    for ch in channels:
        if only is not None and ch.name not in only:
            continue
        try:
            ch.send(kind, text, key)
            result[ch.name] = None
        except Exception as e:  # noqa: BLE001 - any failure must leave the other channels alone
            result[ch.name] = "%s: %s" % (type(e).__name__, e)
    return result
