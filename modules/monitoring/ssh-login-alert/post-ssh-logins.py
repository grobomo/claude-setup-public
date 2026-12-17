#!/usr/bin/env python3
"""post-ssh-logins.py: post every successful SSH login to a GitHub issue.

Run by a 1-minute user timer. Reads sshd's journal lines since a saved
cursor (a bookmark into the journal), and for each "Accepted ..." line
posts ONE comment per run (several logins are batched) to an issue in a
PRIVATE repo, @mentioning the owner (a push only if the token is not
the owner's own account: GitHub skips your own activity).
Failed and invalid attempts are ignored (bots try all day; the daily
digest counts them). Password logins get a loud warning: with key-only
login on they should never happen.

The cursor moves only after a successful post, so a GitHub outage
delays alerts but never loses one. First run: saves the current end of
the journal as the start (no flood of old logins).

No journal access (#369): if this account cannot read sshd's journal,
journalctl just says "No entries" and exits 0, so the alert would go
quiet. Two checks catch it: (1) a probe in default output mode prints
the "not seeing messages from other users" hint on stderr (the hint is
NOT printed with -o json); (2) the sshd query is empty but wtmp
(`last`) has a remote login after the cursor's time. Then: post a
warning once per day, post logins from wtmp instead (user, source,
time; no key), and exit 1 so the unit shows as failed. When access
comes back, the journal path re-posts those logins (duplicates beat
misses).

Copy file (#370): the better fallback. A root unit
(copy-sshd-accepted.py) copies only sshd "Accepted" lines to
ACCEPTED_FILE, which this account can read. When the journal is
closed to us but that file is fresh, logins are posted from it WITH
the key fingerprint, no warning, exit 0. The file keeps its own
bookmark (STATE.file, epoch seconds), so the journal cursor stays
untouched: when journal access returns, logins since then are posted
again from the journal (duplicates beat misses). If wtmp shows a
login the file lacks (unit dead), the wtmp fallback above runs.

Config (env, from ~/.config/claude-setup/ssh-login-alert.env):
  ALERT_REPO   OWNER/REPO of the PRIVATE repo (IPs go there)
  ALERT_ISSUE  issue number to comment on
  STATE        cursor file (default ~/.local/state/claude-setup/ssh-login-cursor)
  JOURNALCTL, GH, LAST  programs (default journalctl, gh, last; tests use fakes)
  ACCEPTED_FILE copy file (default /var/lib/claude-sshd-accepted/accepted.jsonl)
  STATE.file   last copy-file login time posted (epoch seconds)
  STATE.wtmp   last wtmp login time posted (epoch seconds; fallback only)
  STATE.warned date of the last no-access warning (one per day)
Exit: 0 ok, 1 post failed (retried next run) or no journal access,
2 config error.
"""
import datetime, json, os, re, subprocess, sys, time
TAG = "[L4 ssh-login-alert]"  # #434: own speaker tag (board tag L4 ssh-login-alert)

ACCEPTED = re.compile(r"^Accepted (\S+) for (\S+) from (\S+) port (\d+)(?: \S+)?(?:: (.*))?$")
NO_ACCESS_HINT = "not seeing messages from other users"
# `last -i -w --time-format iso` line: user tty ip start ...
WTMP = re.compile(r"^(\S+)\s+(\S+)\s+(\S+)\s+(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:?\d\d)")
# wtmp entry seconds after the cursor's entry before check (2) counts
# it: sshd logs "Accepted" just before the wtmp entry is written.
SLACK = 10


def write_atomic(path, text):
    """#1095: write PATH.tmp in the same dir, fsync, rename over PATH. On
    a full disk the write fails before the rename, so the old file stays
    whole (open(path, "w") truncated it first, then failed)."""
    tmp = path + ".tmp"
    try:
        with open(tmp, "w") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except OSError:
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise


def read_epoch(path, default):
    """Epoch seconds saved in PATH. Missing: `default`. Empty or
    unparsable (a cut-off write): the file's mtime, so only logins after
    the last write post and the alert does not stop (#1095)."""
    if not os.path.exists(path):
        return default
    try:
        return float(open(path).read().strip())
    except (ValueError, OSError):
        print(f"post-ssh-logins: {path} unreadable; using its mtime", file=sys.stderr)
        try:
            return os.stat(path).st_mtime
        except OSError:
            return default


def journal(jctl, args):
    r = subprocess.run([jctl, "-u", "sshd", "-o", "json", "--no-pager"] + args,
                       capture_output=True, text=True, timeout=60)
    out = []
    for line in r.stdout.splitlines():
        try:
            out.append(json.loads(line))
        except ValueError:
            continue
    return out


def journal_hint(jctl):
    """True if journalctl says this account cannot see system messages."""
    r = subprocess.run([jctl, "-u", "sshd", "-n", "0", "--no-pager"],
                       capture_output=True, text=True, timeout=60)
    return NO_ACCESS_HINT in r.stderr + r.stdout


def cursor_time(cursor):
    """Realtime (epoch s) inside a journal cursor ("t=<hex usec>"), or None.
    Cursors are meant to be opaque, so this is best effort."""
    m = re.search(r"(?:^|;)t=([0-9a-f]+)(?:;|$)", cursor)
    return int(m.group(1), 16) / 1e6 if m else None


def wtmp_logins(last, after):
    """Remote logins in wtmp after epoch `after`, oldest first: (t, user, ip)."""
    r = subprocess.run([last, "-i", "-w", "--time-format", "iso"],
                       capture_output=True, text=True, timeout=60)
    out = []
    for line in r.stdout.splitlines():
        m = WTMP.match(line)
        if not m:
            continue
        user, _tty, ip, start = m.groups()
        if user in ("reboot", "shutdown") or ip in ("0.0.0.0", "::"):
            continue  # boot records and local logins
        try:
            t = datetime.datetime.fromisoformat(start).timestamp()
        except ValueError:
            continue
        if t > after:
            out.append((t, user, ip))
    return sorted(out)


def post(gh, repo, issue, body):
    """Every comment gets TAG here, so no path can miss it (#434)."""
    r = subprocess.run([gh, "api", f"repos/{repo}/issues/{issue}/comments",
                        "-f", f"body={TAG} {body}"], capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        print(f"post-ssh-logins: post failed, will retry: {r.stderr.strip()[:200]}",
              file=sys.stderr)
    return r.returncode == 0


def file_entries(path, after):
    """Entries of the copy file newer than epoch `after`, or None if
    the file cannot be read."""
    try:
        text = open(path).read()
    except OSError:
        return None
    out = []
    for line in text.splitlines():
        try:
            e = json.loads(line)
            if int(e["__REALTIME_TIMESTAMP"]) / 1e6 > after:
                out.append(e)
        except (ValueError, KeyError, TypeError):
            continue
    return out


def from_copy_file(gh, last, repo, issue, state, cursor):
    """Post logins from the copy file. Returns an exit code, or None
    if the file cannot be used (caller falls back to wtmp)."""
    path = os.environ.get("ACCEPTED_FILE", "/var/lib/claude-sshd-accepted/accepted.jsonl")
    fstate = state + ".file"
    # first time: start where the journal left off
    since = read_epoch(fstate, cursor_time(cursor) or time.time())
    entries = file_entries(path, since)
    if entries is None:
        return None
    if not entries:
        # wtmp has a login the file lacks: the copier is not running
        if wtmp_logins(last, since + SLACK):
            return None
        write_atomic(fstate, str(since))
        return 0
    logins = [d for d in (describe(e) for e in entries) if d]
    if logins:
        n = len(logins)
        body = (f"@{repo.split('/')[0]} {n} SSH login{'s' if n > 1 else ''} "
                "on the server. Not you? Treat it as a break-in.\n\n" + "\n".join(logins))
        if not post(gh, repo, issue, body):
            return 1
        print(f"post-ssh-logins: posted {n} login(s) from the copy file")
    newest = max(int(e["__REALTIME_TIMESTAMP"]) for e in entries) / 1e6
    write_atomic(fstate, str(newest))
    return 0


def no_access(gh, last, repo, issue, state, cursor, why):
    """Journal unreadable: use the copy file, else warn once a day,
    post logins from wtmp, exit 1."""
    rc = from_copy_file(gh, last, repo, issue, state, cursor)
    if rc is not None:
        return rc
    owner = repo.split("/")[0]
    print(f"post-ssh-logins: cannot read sshd's journal ({why})", file=sys.stderr)
    today = time.strftime("%Y-%m-%d")
    warned = state + ".warned"
    try:
        warned_today = open(warned).read().strip() == today
    except OSError:
        warned_today = False
    if not warned_today:
        body = (f"@{owner} WARNING: the SSH-login alert cannot read sshd's "
                f"journal ({why}). Logins are posted from wtmp for now (no key info). "
                "Fix: put the alert's account in group systemd-journal (README, Needs).")
        if post(gh, repo, issue, body):
            write_atomic(warned, today)
    wstate = state + ".wtmp"
    # first fallback run: start where the journal left off
    since = read_epoch(wstate, cursor_time(cursor) or time.time())
    logins = wtmp_logins(last, since)
    if logins:
        n = len(logins)
        lines = [f"- {time.strftime('%Y-%m-%d %H:%M %Z', time.localtime(t))}: "
                 f"**{u}** from {ip} (from wtmp, key unknown)" for t, u, ip in logins]
        body = (f"@{owner} {n} SSH login{'s' if n > 1 else ''} on the server "
                "(from wtmp, key unknown). Not you? Treat it as a break-in.\n\n"
                + "\n".join(lines))
        if post(gh, repo, issue, body):
            since = logins[-1][0]
            print(f"post-ssh-logins: posted {n} login(s) from wtmp")
    write_atomic(wstate, str(since))
    return 1


def when(e):
    try:
        t = int(e.get("__REALTIME_TIMESTAMP", "0")) / 1e6
    except ValueError:
        return "?"
    return time.strftime("%Y-%m-%d %H:%M %Z", time.localtime(t))


def describe(e):
    m = ACCEPTED.match(e.get("MESSAGE") if isinstance(e.get("MESSAGE"), str) else "")
    if not m:
        return None
    method, user, ip, port, key = m.groups()
    s = f"- {when(e)}: **{user}** from {ip} ({method}"
    s += f", key {key})" if key else ")"
    if method == "password":
        s += " -- PASSWORD login: key-only login should forbid this. Check sshd now."
    return s


def main():
    repo, issue = os.environ.get("ALERT_REPO", ""), os.environ.get("ALERT_ISSUE", "")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repo) or not issue.isdigit():
        print("post-ssh-logins: set ALERT_REPO=OWNER/REPO and ALERT_ISSUE=N "
              "(~/.config/claude-setup/ssh-login-alert.env)", file=sys.stderr)
        return 2
    state = os.environ.get("STATE") or os.path.expanduser(
        "~/.local/state/claude-setup/ssh-login-cursor")
    jctl, gh = os.environ.get("JOURNALCTL", "journalctl"), os.environ.get("GH", "gh")
    last = os.environ.get("LAST", "last")
    os.makedirs(os.path.dirname(state), exist_ok=True)

    cursor, broken = "", None
    if os.path.exists(state):
        try:
            cursor = open(state).read().strip()
        except (OSError, ValueError):
            pass
        if not cursor:  # empty or unreadable: a cut-off write (#1095)
            try:
                broken = os.stat(state).st_mtime
            except OSError:
                broken = time.time()
            print("post-ssh-logins: cursor file unreadable; re-reading the journal "
                  "since its mtime", file=sys.stderr)
            # synthetic cursor, only for cursor_time() in the wtmp checks
            cursor = f"t={int(broken * 1e6):x}"
    if journal_hint(jctl):
        return no_access(gh, last, repo, issue, state, cursor, "journalctl hint")
    if not cursor:
        newest = journal(jctl, ["-n", "1"])
        if newest:
            write_atomic(state, newest[-1]["__CURSOR"])
        print("post-ssh-logins: first run, baseline saved (older logins not posted)")
        return 0

    if broken is not None:  # duplicates beat misses
        entries = journal(jctl, ["--since", f"@{int(broken)}"])
    else:
        entries = journal(jctl, ["--after-cursor=" + cursor])
    if not entries:
        t = cursor_time(cursor)
        if t is not None and wtmp_logins(last, t + SLACK):
            return no_access(gh, last, repo, issue, state, cursor,
                             "journal empty, wtmp has newer logins")
    # Journal readable: end any wtmp episode, so a later one starts from
    # the journal cursor, not from this stale time.
    if os.path.exists(state + ".wtmp"):
        os.remove(state + ".wtmp")
    if not entries:
        return 0
    logins = [d for d in (describe(e) for e in entries) if d]
    if logins:
        n = len(logins)
        body = (f"@{repo.split('/')[0]} {n} SSH login{'s' if n > 1 else ''} "
                "on the server. Not you? Treat it as a break-in.\n\n" + "\n".join(logins))
        if not post(gh, repo, issue, body):
            return 1
        print(f"post-ssh-logins: posted {n} login(s)")
    write_atomic(state, entries[-1]["__CURSOR"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
