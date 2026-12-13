"""Shared quarantine step (decision 0033): a Haiku with NO tools
summarizes untrusted text; the agent firewall scans raw text and
summary. Used by summarize-reddit-quarantined and
summarize-url-quarantined.

Env: CLAUDE_BIN, SCOPE_CMD (RAM cap), FIREWALL_LOG.
"""
import json
import os
import shlex
import subprocess
import tempfile
import time

import agent_firewall as fw

CLAUDE_BIN = os.environ.get("CLAUDE_BIN", "/usr/bin/claude")
SCOPE_CMD = shlex.split(os.environ.get(
    "SCOPE_CMD", "systemd-run --user --scope -q -p MemoryMax=250M -p MemorySwapMax=100M"))
LOG = os.environ.get("FIREWALL_LOG", os.path.expanduser(
    "~/.local/state/claude-setup/agent-firewall.log"))


def log_flags(source, flags, text):
    if not flags:
        return
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    fd = os.open(LOG, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(fd, "a", encoding="utf-8") as f:
        f.write(json.dumps({"at": time.strftime("%Y-%m-%d %H:%M:%S %Z"),
                            "source": source, "flags": flags,
                            "head": text[:200]}) + "\n")


def summarize(raw, source, prompt):
    """Return (raw_flags, summary, summary_flags), or (None, why, None)
    if the Haiku failed. The raw text is never returned."""
    raw_flags = fw.scan(raw)
    log_flags(source + " (raw)", raw_flags, raw)
    with tempfile.TemporaryDirectory() as empty:      # no files to read
        # --restricted: ignore user settings, so MY hooks (Stop hook hands
        # out user items!) never run in this Haiku.
        cmd = SCOPE_CMD + [CLAUDE_BIN, "-p", prompt, "--restricted", "--model", "haiku",
                           "--tools", "", "--disallowedTools", "mcp__*",
                           "--strict-mcp-config", "--max-turns", "3",  # headroom; no tools = no loop
                           "--output-format", "json"]
        try:
            h = subprocess.run(cmd, input=fw.wrap(raw, source), cwd=empty,
                               capture_output=True, text=True, timeout=180)
            d = json.loads(h.stdout) if h.stdout.strip() else None
            why = f"exit {h.returncode}: {h.stderr.strip()[:200]}"
        except subprocess.TimeoutExpired:
            d, why = None, "timeout"
        except ValueError:
            d, why = None, "not JSON"
    if isinstance(d, dict) and d.get("is_error"):     # CLI error metadata only
        why, d = f"{d.get('subtype')} {d.get('errors')}", None
    if not isinstance(d, dict) or not isinstance(d.get("result"), str):
        return None, why, None
    summary = d["result"].strip()
    sum_flags = fw.scan(summary)
    log_flags(source + " (summary)", sum_flags, summary)
    return raw_flags, summary, sum_flags


def report(raw_flags, summary, source):
    """The two lines a caller prints: raw screen, wrapped summary."""
    return ("raw screen: " + ("SUSPECT: " + ", ".join(raw_flags) if raw_flags else "clean")
            + "\n" + fw.wrap(summary, source + " (Haiku summary)"))
