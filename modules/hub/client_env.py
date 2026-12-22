"""Hub client settings: socket path and this account's token (#1992).

socket_path(env_name): env var if set, else /run/claude-hub/hub.sock.
token(): HUB_AGENT_TOKEN if set, else the file named by HUB_TOKEN_FILE,
else /etc/claude-hub/tokens.d/ACCOUNT (install-hub.sh, #1983). A token
file must hold hex only (whitespace stripped). The token is never
printed; errors name the file, not its content.
"""
import os, pwd, re

DEFAULT_SOCKET = "/run/claude-hub/hub.sock"
TOKEN_DIR = "/etc/claude-hub/tokens.d"
_HEX = re.compile(r"[0-9a-fA-F]+")


class ClientEnvError(Exception):
    """One line, safe to print: never holds the token."""


def socket_path(env_name="HUB_SOCKET"):
    return os.environ.get(env_name) or DEFAULT_SOCKET


def token_file():
    return os.environ.get("HUB_TOKEN_FILE") or os.path.join(
        TOKEN_DIR, pwd.getpwuid(os.getuid()).pw_name)


def token():
    t = os.environ.get("HUB_AGENT_TOKEN")
    if t:
        return t
    path = token_file()
    try:
        with open(path, encoding="ascii", errors="replace") as f:
            t = f.read(4096).strip()
    except OSError as e:
        raise ClientEnvError("hub token file %s: %s" % (path, e.strerror or "unreadable"))
    if not _HEX.fullmatch(t):
        raise ClientEnvError("hub token file %s: not a hex token" % path)
    return t
