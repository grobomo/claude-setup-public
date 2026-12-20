#!/usr/bin/python3 -I
"""PreToolUse firewall hook (#1617, decision 0142).

Claude Code runs this before WebFetch, WebSearch, Bash and Read and
sends the call as JSON on stdin. It sends outside content through the
agent firewall instead of letting an agent fetch it raw:

  WebFetch, WebSearch     denied: use fetch-url-safely or
                          summarize-url-quarantined (code fetch, SSRF
                          guards, Haiku with no tools)
  Bash with curl / wget   denied, except a call whose every word is a
                          flag or a loopback URL (live checks), and one
                          simple call of a safe tool under
                          modules/agent-firewall/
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
import json, os, re, shlex, sys, time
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

SAFE_TOOLS = ("fetch-url-safely", "summarize-url-quarantined",
              "summarize-reddit-quarantined", "scan-agent-handoff")
WORD = re.compile(r"[^\s;&|()`$<>]+")
SEGMENT = re.compile(r"[;&|\n()`]")
FETCH_NAMES = ("curl", "wget")
# flags whose next word is a value (file, header, number), not a host
VALUE_FLAGS = {"-o", "-H", "-d", "-X", "-m", "-w", "-A", "-O", "-T", "-e",
               "--output", "--header", "--data", "--request", "--max-time",
               "--write-out", "--user-agent", "--connect-timeout", "--retry",
               "--data-raw", "--data-binary", "--output-dir"}
LOOPBACK = {"127.0.0.1", "localhost", "::1"}
SHELL_META = re.compile(r"[;&|$`()<>\n\\'\"]")
READ_CAP = 1_000_000


def download_dirs():
    raw = os.environ.get("FIREWALL_DOWNLOAD_DIRS")
    dirs = raw.split(":") if raw is not None else [
        "~/Downloads", "~/.cache/agent-firewall/downloads"]
    return [os.path.realpath(os.path.expanduser(d)) for d in dirs if d]


def is_safe_tool_call(cmd, cwd):
    """One simple command whose program is a real safe tool in modules/agent-firewall."""
    if SHELL_META.search(cmd):
        return False
    words = cmd.split()
    if not words or "/" not in words[0]:
        return False
    real = os.path.realpath(os.path.join(cwd or os.getcwd(), os.path.expanduser(words[0])))
    parent = os.path.dirname(real)
    return (os.path.basename(real) in SAFE_TOOLS and os.path.isfile(real)
            and os.path.basename(parent) == "agent-firewall"
            and os.path.basename(os.path.dirname(parent)) == "modules")


def loopback_url(word):
    u = urlsplit(word)
    return (u.scheme in ("http", "https") and "@" not in u.netloc
            and (u.hostname or "") in LOOPBACK and u.port != 0)


def fetcher_ok(words):
    """words after curl/wget: only flags, their values and loopback URLs."""
    urls, skip = 0, False
    for w in words:
        if skip:
            skip = False
        elif w.startswith("-"):
            if "=" in w or "://" in w or "@" in w:
                return False
            skip = w in VALUE_FLAGS
        elif loopback_url(w):
            urls += 1
        else:
            return False
    return urls > 0


def decide_bash(cmd, cwd=None):
    """Return a reason to deny, or None."""
    why = "curl/wget fetches outside content raw"
    if is_safe_tool_call(cmd.strip(), cwd):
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
        idx = [i for i, w in enumerate(words)
               if w.rsplit("/", 1)[-1] in FETCH_NAMES]
        if idx and not fetcher_ok(words[idx[0] + 1:]):
            return why
        if len(idx) > 1:
            return why
    return None


def decide_read(path):
    try:
        real = os.path.realpath(path)
        if not any(real == d or real.startswith(d + os.sep) for d in download_dirs()):
            return None
        with open(real, "rb") as f:
            text = f.read(READ_CAP).decode("utf-8", "replace")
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
        return decide_bash(str(inp.get("command", "")), call.get("cwd"))
    if tool == "Read":
        return decide_read(str(inp.get("file_path", "")))
    return None


def log(call, why):
    try:
        p = os.environ.get("FIREWALL_HOOK_LOG") or os.path.expanduser(
            "~/.local/state/claude-setup/firewall-hook.log")
        os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
        what = " ".join(json.dumps(call.get("tool_input") or {}).split())[:80]
        fd = os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        with os.fdopen(fd, "a") as f:
            f.write("%s %s deny %s | %s\n" % (time.strftime("%Y-%m-%dT%H:%M:%S%z"),
                                              call.get("tool_name"), why, what))
    except Exception:
        pass  # logging must never turn a deny into an allow or a crash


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
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse", "permissionDecision": "deny",
            "permissionDecisionReason": why + ". Use modules/agent-firewall: "
            "fetch-url-safely URL, summarize-url-quarantined URL, "
            "scan-agent-handoff for a file."}}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
