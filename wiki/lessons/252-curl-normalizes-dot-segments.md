# Lesson: curl removes ".." from a URL before sending it, so a path-traversal test needs --path-as-is (#252)

The md reader test sent `/api/md/o/docs/main/wiki/../a.md` and expected 404 (the server rejects dot segments). It got 502: curl had already turned the URL into `/api/md/o/docs/main/a.md`, a valid path, so the server asked GitHub for a file that does not exist. The server check was never reached. The test looked like it covered traversal while it covered something else. `man curl` on this machine, option `--path-as-is`: "Normally curl squashes or merges them [/../ and /./] according to standards". Browsers normalize the same way, so a real attacker would use a raw client; the test must too.

Check: in a traversal test, print what the server received (or use `curl --path-as-is`), and make sure the failing case fails for the reason you think.
