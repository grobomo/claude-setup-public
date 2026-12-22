"""Deadman alert channels (#1784, plan rebuild-phase-2 step 3).

One interface: Channel.send(kind, text, key, topic=None) returns normally on success and
raises on failure. kind is "alert" or "recovered"; key names the outage, so a
repeated send of the same message is harmless. topic is the alert TYPE ("ping",
"backup"); only hc: uses it (one check per type, #2046), the others ignore it. Only the file backend exists
here (a directory of files: tests, and a last-resort local record). The
ntfy and GitHub backends (step 3b, #1993) plug into parse_channels().

Spec string (env DEADMAN_CHANNELS): comma separated entries:
  file:DIR
  ntfy:TOPIC_FILE              (base URL: env DEADMAN_NTFY_URL, default https://ntfy.sh)
  github:TOKEN_FILE:OWNER/REPO (base URL: env DEADMAN_GITHUB_API, default https://api.github.com)
  hc:URL_FILE                  (URL_FILE: https://hc-ping.com/PING_KEY; env DEADMAN_HC_URL replaces
                                scheme and host, for tests; state: DEADMAN_DIR/hc-slugs.json)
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
HC_TICK_EVERY = 3600  # hc: a success ping per closed slug at most this often (seconds)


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

    def send(self, kind, text, key, topic=None):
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


HC_BODY_MAX = 100000  # Healthchecks stores the first 100 kB of a ping body (docs/http_api)


def hc_slug(key):
    """Alert key -> check slug: lowercase, [a-z0-9-], anything else becomes '-'."""
    return re.sub(r"[^a-z0-9-]", "-", str(key).lower()) or "-"


class HcChannel(Channel):
    """One Healthchecks check per alert TYPE (slug "deadman-" + topic, e.g. deadman-ping,
    deadman-backup), not per outage, so the account never fills up with one check per
    outage (#2046). Without a topic the slug comes from the key (old behaviour).
    Auto-created with ?create=1. alert: POST URL/SLUG/fail with the text;
    recovered: POST URL/SLUG (success).
    A ping cannot set period or grace (docs/autoprovisioning), so an auto-created
    check (1 day + 1 h) would alert as late once recovered. tick() therefore sends
    a success ping to every known slug whose alert is closed, at most once an hour
    each (last ping time kept in hc-slugs.json under "_pinged"), so the run
    interval of deadman-check never matters for rate limits."""

    def __init__(self, url_file):
        self.url_file = url_file
        self.name = "hc:" + url_file

    def _state(self):
        d = os.environ.get("DEADMAN_DIR") or os.path.expanduser("~/deadman")
        return os.path.join(d, "hc-slugs.json")

    def _load(self):
        try:
            with open(self._state()) as f:
                v = json.load(f)
            return v if isinstance(v, dict) else {}
        except (OSError, ValueError):
            return {}

    def _save(self, known):
        os.makedirs(os.path.dirname(self._state()), exist_ok=True)
        write_atomic(self._state(), json.dumps(known, sort_keys=True))

    def _ping(self, slug, suffix, text):
        url = read_secret(self.url_file).rstrip("/")
        parts = urllib.parse.urlsplit(url)
        key = parts.path.strip("/").rsplit("/", 1)[-1]
        if not key or not parts.scheme:
            raise RuntimeError("hc url file %s: want https://hc-ping.com/PING_KEY" % self.url_file)
        base = os.environ.get("DEADMAN_HC_URL", "").rstrip("/") or (parts.scheme + "://" + parts.netloc)
        full = "%s%s/%s%s?create=1" % (base, parts.path.rstrip("/"), slug, suffix)
        body = text.encode("utf-8")[:HC_BODY_MAX]
        try:
            http("POST", full, {"Content-Type": "text/plain; charset=utf-8"}, body, url)
        except Exception as e:  # noqa: BLE001 - the ping key is in the URL: scrub it from any error
            raise RuntimeError(str(e).replace(url, "***").replace(key, "***")) from None

    @staticmethod
    def slug_for(key, topic=None):
        return hc_slug("deadman-" + topic) if topic else hc_slug(key)

    def send(self, kind, text, key, topic=None):
        slug = self.slug_for(key, topic)
        self._ping(slug, "/fail" if kind == "alert" else "", text)
        known = self._load()
        known[slug] = "open" if kind == "alert" else "closed"
        self._save(known)

    def tick(self, open_keys, open_topics=()):
        """Success ping for each known closed slug (once an hour each), so it never goes late.
        A slug is skipped only if its own alert is open."""
        skip = {hc_slug(k) for k in open_keys} | {self.slug_for(None, t) for t in open_topics}
        known = self._load()
        pinged = known.get("_pinged")
        if not isinstance(pinged, dict):
            pinged = known["_pinged"] = {}
        t = clock_now()
        for slug, state in sorted(known.items()):
            if slug == "_pinged" or state != "closed" or slug in skip:
                continue
            last = pinged.get(slug)
            if isinstance(last, int) and 0 <= t - last < HC_TICK_EVERY:
                continue
            self._ping(slug, "", "deadman: no open alert for this check")
            pinged[slug] = t
            self._save(known)


def clock_now():
    """Seconds now; DEADMAN_CLOCK_FILE or HUB_CLOCK_FILE (tests) replace the local clock."""
    f = os.environ.get("DEADMAN_CLOCK_FILE") or os.environ.get("HUB_CLOCK_FILE")
    if f:
        with open(f) as fh:
            return int(fh.read().strip())
    return int(time.time())


def tick(channels, open_keys, open_topics=()):
    """Quiet-tick hook for backends that need it (hc). Never raises; returns {name: error}."""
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
        elif scheme == "hc" and arg:
            out.append(HcChannel(arg))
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
