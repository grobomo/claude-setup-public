#!/usr/bin/python3 -I
"""PreToolUse firewall hook (#1617, decision 0144).

Claude Code runs this before WebFetch, WebSearch, Bash and Read and
sends the call as JSON on stdin. It sends outside content through the
agent firewall instead of letting an agent fetch it raw:

  WebFetch, WebSearch     denied: use fetch-url-safely or
                          summarize-url-quarantined (code fetch, SSRF
                          guards, Haiku with no tools)
  Bash with curl / wget   denied, except a call that starts with the
                          fetcher (no VAR=..., env, command, exec before
                          it) and has only allowlisted flags and loopback
                          URLs (live checks), and one simple call of a
                          safe tool by its exact path in the root-owned
                          /usr/local/lib/claude-firewall/
  Read of a downloaded    file text is screened with scan(); denied
  file                    when a rule hits (hidden unicode, injected
                          instructions); download dirs: FIREWALL_DOWNLOAD_DIRS

Fail closed: any error inside the hook prints a deny. The managed
settings also set "onFailure": "block" for crashes and timeouts.
A tripwire, not a sandbox: a shell can still spell a fetch another
way (python, nc); the guard's activity scan reads those afterwards.
Every decision that is not a plain allow is logged (mode 600, 80
chars, FIREWALL_HOOK_LOG).
"""
import json, os, re, shlex, subprocess, sys, time
from urllib.parse import urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
# installed: agent_firewall.py sits next to this script (root-owned dir);
# in the repo it is one folder up.
for _p in (HERE, os.path.join(HERE, "..")):
    if os.path.exists(os.path.join(_p, "agent_firewall.py")):
        sys.path.insert(0, _p)
        break
try:
    import agent_firewall  # noqa: E402
except Exception:  # a missing or broken module must block, not crash open
    agent_firewall = None

INSTALLED = "/usr/local/lib/claude-firewall"
# env overrides (tests) count only for a copy outside the installed dir:
# a project settings "env" block must not be able to move them
TEST_COPY = os.path.realpath(HERE) != INSTALLED


def override(name, default):
    return os.environ.get(name, default) if TEST_COPY else default


SAFE_DIR = override("FIREWALL_SAFE_DIR", INSTALLED)
SAFE_TOOLS = ("fetch-url-safely", "summarize-url-quarantined",
              "scan-agent-handoff")
WORD = re.compile(r"[^\s;&|()`$<>]+")
SEGMENT = re.compile(r"[;&|\n()`]")
FETCH_NAMES = ("curl", "wget")
# explicit flag allowlists; every other flag denies (proxy -x, config -K,
# input list -i, -e http_proxy=..., --url, -T, attached values, "=" forms).
# NOFLAG: single letters that may be combined (-sS); VALUE: the next word
# is a value (file, header, number), not a host.
FLAGS = {
    "curl": {
        "noflag": set("sSfLIiv"),
        "long": {"--silent", "--show-error", "--fail", "--location", "--head",
                 "--include", "--verbose", "--compressed"},
        "value": {"-o", "-H", "-d", "-X", "-m", "-w", "-A", "--output",
                  "--header", "--data", "--request", "--max-time",
                  "--write-out", "--user-agent", "--connect-timeout",
                  "--retry", "--data-raw", "--data-binary"}},
    "wget": {
        "noflag": set("qS"),
        "long": {"--quiet", "--no-verbose", "--server-response", "--spider"},
        "value": {"-O", "-T", "-t", "-U", "--output-document", "--timeout",
                  "--tries", "--user-agent", "--header"}},
}
SHELL_KW = {"if", "then", "elif", "else", "while", "until", "do", "!", "{"}
LOOPBACK = {"127.0.0.1", "localhost", "::1"}
SHELL_META = re.compile(r"[;&|$`()<>\n\\'\"]")
READ_CAP = 1_000_000  # larger downloaded files are denied, not half-scanned


def download_dirs():
    raw = override("FIREWALL_DOWNLOAD_DIRS", None)
    dirs = raw.split(":") if raw is not None else [
        "~/Downloads", "~/.cache/agent-firewall/downloads"]
    return [os.path.realpath(os.path.expanduser(d)) for d in dirs if d]


def is_safe_tool_call(cmd):
    """One simple command: the exact root-owned path of a safe tool."""
    if SHELL_META.search(cmd):
        return False
    words = cmd.split()
    if not words or not os.path.isabs(words[0]):
        return False
    real = os.path.realpath(words[0])
    return (os.path.basename(real) in SAFE_TOOLS and os.path.isfile(real)
            and real == os.path.join(os.path.realpath(SAFE_DIR),
                                     os.path.basename(real)))


def loopback_url(word):
    u = urlsplit(word)
    return (u.scheme in ("http", "https") and "@" not in u.netloc
            and (u.hostname or "") in LOOPBACK and u.port != 0)


def fetcher_ok(name, words):
    """words after curl/wget: allowlisted flags, their values, loopback URLs."""
    allow = FLAGS[name]
    urls, skip = 0, False
    for w in words:
        if skip:
            skip = False
        elif w.startswith("--"):
            if w in allow["long"]:
                continue
            if w not in allow["value"]:
                return False
            skip = True
        elif w.startswith("-") and len(w) > 1:
            if w in allow["value"]:
                skip = True
            elif not (set(w[1:]) <= allow["noflag"]):
                return False
        elif loopback_url(w):
            urls += 1
        else:
            return False
    return urls > 0 and not skip


def decide_bash(cmd):
    """Return a reason to deny, or None."""
    why = "curl/wget fetches outside content raw"
    if is_safe_tool_call(cmd.strip()):
        return None
    found = False
    for w in WORD.findall(cmd):
        plain = re.sub(r"['\"\\]", "", w)
        if plain.rsplit("/", 1)[-1] in FETCH_NAMES:
            if plain != w:
                return why + " (quoted or escaped name)"
            found = True
    if not found:
        return None
    if re.search(r"[$`]", cmd):
        return why + " (shell expansion)"
    for seg in SEGMENT.split(cmd):
        words = shlex.split(seg)
        while words and words[0] in SHELL_KW:
            words = words[1:]
        idx = [i for i, w in enumerate(words)
               if w.rsplit("/", 1)[-1] in FETCH_NAMES]
        if not idx:
            continue
        # the fetcher must be the first word: no VAR=x, env, command, exec
        if idx != [0]:
            return why + " (prefix or wrapper before the fetcher)"
        if not fetcher_ok(words[0].rsplit("/", 1)[-1], words[1:]):
            return why
    return None


def decide_read(path):
    try:
        real = os.path.realpath(path)
        if not any(real == d or real.startswith(d + os.sep) for d in download_dirs()):
            return None
        with open(real, "rb") as f:
            if os.fstat(f.fileno()).st_size > READ_CAP:
                return "downloaded file is too large to screen (over %d bytes)" % READ_CAP
            text = f.read(READ_CAP + 1).decode("utf-8", "replace")
    except FileNotFoundError:
        return None  # nothing to read; the tool reports it
    rules = agent_firewall.scan(text)
    if rules:
        return "downloaded file is flagged by the firewall screen (%s)" % ",".join(rules)
    return None


def decide(call):
    tool, inp = call.get("tool_name", ""), call.get("tool_input") or {}
    if tool in ("WebFetch", "WebSearch"):
        return "%s fetches outside content raw" % tool
    if tool == "Bash":
        return decide_bash(str(inp.get("command", "")))
    if tool == "Read":
        return decide_read(str(inp.get("file_path", "")))
    return None


def log(call, why):
    try:
        p = override("FIREWALL_HOOK_LOG", None) or os.path.expanduser(
            "~/.local/state/claude-setup/firewall-hook.log")
        os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
        what = " ".join(json.dumps(call.get("tool_input") or {}).split())[:80]
        fd = os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        with os.fdopen(fd, "a") as f:
            f.write("%s %s deny %s | %s\n" % (time.strftime("%Y-%m-%dT%H:%M:%S%z"),
                                              call.get("tool_name"), why, what))
    except Exception:
        pass  # logging must never turn a deny into an allow or a crash


def master_log(call, why):
    """One master-log line per deny (#2968). Best effort: no payload text
    (untrusted), short timeout, exit code ignored."""
    try:
        cmd = override("MASTER_LOG_CMD", os.path.join(
            HERE, "..", "..", "..", "tools", "master-log"))
        if not os.path.exists(cmd):
            return  # installed copy: no writer next to it
        tool = str(call.get("tool_name") or "unknown")[:40]
        subprocess.run([sys.executable, "-I", cmd, "add", "agent-firewall",
                        "agent-firewall.denied", "1", tool, why[:120]],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=3)
    except Exception:
        pass  # the log must never change the deny


def main():
    try:
        if agent_firewall is None:
            raise ImportError("agent_firewall")
        call = json.load(sys.stdin)
        if not isinstance(call, dict):
            raise ValueError("input is not an object")
        why = decide(call)
        if why:
            log(call, why)
    except Exception as x:  # fail closed
        why = "firewall hook could not decide (%s)" % type(x).__name__
        call = {}
        log(call, why)
    if why:
        master_log(call, why)
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse", "permissionDecision": "deny",
            "permissionDecisionReason": why + ". Use the firewall tools: "
            "/usr/local/lib/claude-firewall/fetch-url-safely URL, "
            "summarize-url-quarantined URL, scan-agent-handoff for a file."}}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
