#!/usr/bin/env python3
"""PreToolUse firewall hook (#1617, decision 0142).

Claude Code runs this before WebFetch, WebSearch, Bash and Read and
sends the call as JSON on stdin. It sends outside content through the
agent firewall instead of letting an agent fetch it raw:

  WebFetch, WebSearch     denied: use fetch-url-safely or
                          summarize-url-quarantined (code fetch, SSRF
                          guards, Haiku with no tools)
  Bash with curl / wget   denied, except calls whose every URL is
                          loopback (live checks) and the safe tools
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
import json, os, re, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
# installed: agent_firewall.py sits next to this script (root-owned dir);
# in the repo it is one folder up.
for _p in (HERE, os.path.join(HERE, "..")):
    if os.path.exists(os.path.join(_p, "agent_firewall.py")):
        sys.path.insert(0, _p)
        break
import agent_firewall  # noqa: E402

SAFE_TOOLS = ("fetch-url-safely", "summarize-url-quarantined",
              "summarize-reddit-quarantined", "scan-agent-handoff")
FETCHER = re.compile(r"(?:^|[\s;&|(`$])(curl|wget)(?=\s|$)")
URL = re.compile(r"https?://([^\s/:'\"?#]+|\[[0-9a-fA-F:]+\])", re.I)
LOOPBACK = {"127.0.0.1", "localhost", "[::1]"}
READ_CAP = 1_000_000


def download_dirs():
    raw = os.environ.get("FIREWALL_DOWNLOAD_DIRS")
    dirs = raw.split(":") if raw is not None else [
        "~/Downloads", "~/.cache/agent-firewall/downloads"]
    return [os.path.realpath(os.path.expanduser(d)) for d in dirs if d]


def decide_bash(cmd):
    """Return a reason to deny, or None."""
    first = cmd.strip().split(None, 1)[0] if cmd.strip() else ""
    if os.path.basename(first) in SAFE_TOOLS:
        return None
    n = len(FETCHER.findall(cmd))
    if not n:
        return None
    hosts = [h.lower() for h in URL.findall(cmd)]
    if hosts and all(h in LOOPBACK for h in hosts) and n <= len(hosts):
        return None
    return "curl/wget fetches outside content raw"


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
        return decide_bash(str(inp.get("command", "")))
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
