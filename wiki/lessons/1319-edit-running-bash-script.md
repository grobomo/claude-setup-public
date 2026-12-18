# Lesson: never edit a bash script in place while a copy of it runs; write a new file and rename it (#1319)
Topics: shell-and-scripts deploy-and-services

Bash reads a script from disk as it runs, by byte offset, a few commands at a time. On 2026-12-18 I inserted one line at the top of the merge-train script (`sed -i '3i export PATH=...'`) while two trains ran it. Their current `for` loop was already parsed, so they kept going; but when the loop ends, bash reads on from the old offset, which now points about 70 bytes earlier in the new text, and runs a fragment of the old loop.

Two ways to stay safe:
- Write the new version to a temp file in the same folder, then `mv` it over the old one. `mv` swaps the directory entry; the running bash keeps reading the old file (it holds it open).
- Or wrap the whole body in `main() { ...; }; main "$@"; exit`, so bash parses everything before it runs anything.

Also from the same fix: a systemd-run unit starts with a bare PATH, so `gh` in `~/.local/bin` was "command not found" in some trains. Set PATH inside the script, not in each unit.

Check: `grep -n 'sed -i' ` on any script you are about to change; run `pgrep -af SCRIPT` first. Running? Use the temp file + mv.
