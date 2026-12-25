"""Deadman alert channels (#1784, plan rebuild-phase-2 step 3).

One interface: Channel.send(kind, text, key, topic=None) returns normally on success and
raises on failure. kind is "alert" or "recovered"; key names the outage, so a
repeated send of the same message is harmless. topic is the alert TYPE ("ping",
"backup"); no backend uses it now (hc: was removed), they all ignore it. Only the file backend exists
here (a directory of files: tests, and a last-resort local record). The
GitHub and webpush backends plug into parse_channels(). ntfy was removed
(decision 0171) and hc: (group-watch decision): both are refused with an error.

Spec string (env DEADMAN_CHANNELS): comma separated entries:
  file:DIR
  webpush:SUBS_FILE:KEY_FILE   (the app's push-subs.json copy and the VAPID private key PEM)
  github:TOKEN_FILE:OWNER/REPO (base URL: env DEADMAN_GITHUB_API, default https://api.github.com)
Secret files are read at send time and must be regular files (no symlink), owned
by the running user, mode 0600 or stricter. The secret never goes into an error.
"""
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request

TIMEOUT = 10  # seconds per HTTP call


def alias_old_pod_names():
    """Renamed pod -> group (#2850): an old POD_* variable fills the GROUP_* one that is unset, and the old
    ~/.config/claude-setup/pod-peers is used while group-peers is missing. Children inherit the result."""
    for k, v in list(os.environ.items()):
        if k.startswith("POD_"):
            os.environ.setdefault("GROUP_" + k[4:], v)
    d = os.path.expanduser("~/.config/claude-setup/")
    if not os.environ.get("GROUP_PEERS") and not os.path.exists(d + "group-peers") and os.path.exists(d + "pod-peers"):
        os.environ["GROUP_PEERS"] = d + "pod-peers"


alias_old_pod_names()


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

    def send(self, kind, text, key, topic=None):
        raise NotImplementedError


class FileChannel(Channel):
    """Writes DIR/KIND-KEY.txt (temp file then rename). Same key twice: same file."""

    def __init__(self, directory):
        self.dir = directory
        self.name = "file:" + directory

    def send(self, kind, text, key, topic=None):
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
        # 401/403 = the token or key was refused, not an outage (#2822).
        hint = " (auth refused: check the token or key file)" if e.code in (401, 403) else ""
        raise RuntimeError("%s %s: HTTP %d%s" % (method, urllib.parse.urlsplit(url).path.replace(secret, "***"), e.code, hint)) from None
    except Exception as e:  # noqa: BLE001
        msg = str(getattr(e, "reason", e)).replace(secret, "***")
        raise RuntimeError("%s %s: %s" % (method, urllib.parse.urlsplit(url).netloc, msg)) from None
    return json.loads(raw) if raw.strip() else None


def _deadline_push():
    """The Web Push code of the comms app (decision 0150), reused, not copied (0171)."""
    import sys
    d = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "comms-app")
    if d not in sys.path:
        sys.path.insert(0, d)
    import deadline_push
    return deadline_push


class WebPushChannel(Channel):
    """One Web Push per send to every subscription in SUBS_FILE (the app's
    push-subs.json, copied from the main host), signed with the VAPID key in
    KEY_FILE. Sent from the VPS, so it works while the main host is down (0171).
    404/410 = dead subscription: reported as the error; the file is left alone
    (the main host owns the list)."""

    TITLES = {"alert": "Deadman alert", "recovered": "Deadman recovered"}

    def __init__(self, subs_file, key_file):
        self.subs_file, self.key_file = subs_file, key_file
        self.name = "webpush:%s:%s" % (subs_file, key_file)

    def send(self, kind, text, key, topic=None):
        pem = read_secret(self.key_file).encode() + b"\n"
        try:
            subs = json.loads(read_secret(self.subs_file))
        except ValueError:
            raise RuntimeError("subs file %s: not JSON" % self.subs_file) from None
        if not isinstance(subs, list) or not subs:
            raise RuntimeError("subs file %s: no subscription" % self.subs_file)
        dp = _deadline_push()
        msg = json.dumps({"title": self.TITLES.get(kind, "Deadman"), "body": text}).encode()
        bad = []
        for i, sub in enumerate(subs):
            try:
                code = dp.send_push(sub, msg, pem)
            except (KeyError, TypeError, ValueError) as e:
                code = "bad entry (%s)" % type(e).__name__
            if code in (404, 410):
                bad.append("sub %d: HTTP %d (dead subscription)" % (i, code))
            elif not (isinstance(code, int) and 200 <= code < 300):
                bad.append("sub %d: %s" % (i, "network error" if code == 0 else code))
        if bad:
            raise RuntimeError("; ".join(bad))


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

    def send(self, kind, text, key, topic=None):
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


def clock_now():
    """Seconds now; DEADMAN_CLOCK_FILE or HUB_CLOCK_FILE (tests) replace the local clock."""
    f = os.environ.get("DEADMAN_CLOCK_FILE") or os.environ.get("HUB_CLOCK_FILE")
    if f:
        with open(f) as fh:
            return int(fh.read().strip())
    return int(time.time())


def tick(channels, open_keys, open_topics=()):
    """Quiet-tick hook for backends that need it (none now). Never raises; returns {name: error}."""
    result = {}
    for ch in channels:
        fn = getattr(ch, "tick", None)
        if fn is None:
            continue
        try:
            fn(open_keys, open_topics)
            result[ch.name] = None
        except Exception as err:  # noqa: BLE001 - a failed tick never fails the run
            result[ch.name] = "%s: %s" % (type(err).__name__, err)
    return result


HC_REFUSED = ("hc channel %r removed (see the group-watch decision record in "
              "wiki/decisions): use webpush or github")


def parse_channels(spec):
    out = []
    for part in (spec or "").split(","):
        part = part.strip()
        if not part:
            continue
        scheme, _, arg = part.partition(":")
        if scheme == "file" and arg:
            out.append(FileChannel(arg))
        elif scheme == "ntfy":
            raise ValueError("ntfy channel %r removed (decision 0171): use webpush:SUBS_FILE:KEY_FILE" % part)
        elif scheme == "webpush":
            subs, _, keyf = arg.partition(":")
            if not subs or not keyf:
                raise ValueError("bad webpush channel %r (want webpush:SUBS_FILE:KEY_FILE)" % part)
            out.append(WebPushChannel(subs, keyf))
        elif scheme == "hc":
            raise ValueError(HC_REFUSED % part)
        elif scheme == "github":
            path, _, repo = arg.rpartition(":")
            if not path or not re.fullmatch(r"[\w.-]+/[\w.-]+", repo):
                raise ValueError("bad github channel %r (want github:TOKEN_FILE:OWNER/REPO)" % part)
            out.append(GithubChannel(path, repo))
        else:
            raise ValueError("unknown channel %r" % part)
    return out


def deliver(channels, kind, text, key, only=None, topic=None):
    """Send on every channel (or only the names in `only`); one failure never
    stops the others. Returns {name: error text or None}."""
    result = {}
    for ch in channels:
        if only is not None and ch.name not in only:
            continue
        try:
            if topic is None:
                ch.send(kind, text, key)  # a backend written before topic keeps working
            else:
                ch.send(kind, text, key, topic=topic)
            result[ch.name] = None
        except Exception as e:  # noqa: BLE001 - any failure must leave the other channels alone
            result[ch.name] = "%s: %s" % (type(e).__name__, e)
    return result
