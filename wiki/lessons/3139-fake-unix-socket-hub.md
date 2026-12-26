# Lesson: a hub client is tested against a 30-line fake hub on a Unix socket, not the live one (#3139)
Topics: testing shell-and-scripts

- What: tools/print-hub-tasks talks to the hub over a Unix socket. The test starts a tiny `socketserver.UnixStreamServer` in the temp dir and points HUB_SOCKET and HUB_AGENT_TOKEN at it.
- Gotcha: `BaseHTTPRequestHandler` logs the client address, and a Unix socket has none; override `get_request` to return a fake address and `log_message` to stay quiet, or every request crashes.
- Wait for a marker file the server writes after bind (`SOCK.up`), not a fixed sleep.
- Hub down is then a plain `kill`: the same test proves the exit 1 path.
