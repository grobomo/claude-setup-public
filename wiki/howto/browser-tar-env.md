# Pin the browser image tar for workers (#715)
<!-- Index: Pin the browser image tar for workers || root-owned /etc pin file + gsu plan so the check may load the shared tar (#715) -->

`tools/check-comms-app-browser` refuses to `podman load` the shared tar unless it knows the owner and the sha256 ([0076](../decisions/0076-shared-browser-tar-in-var-tmp.md)). Workers cannot write `/etc`, so the pin lives in `/etc/claude-setup/browser-tar.env` (root:root, 644). The check reads it when `BROWSER_TAR_OWNER` / `BROWSER_TAR_SHA256` are not in the environment, and refuses a file that is not root-owned or is group/world-writable.

The file is made by `tools/write-browser-tar-env` (owner read from the tar, hash computed; no names in the repo). Redo it whenever the tar is saved again.

## gsu plan (needs root; the manager asks the user)
`wiki/queue/715.steps` (#874) does it: it installs `modules/comms-app/pin-browser-tar.sh` as `/usr/local/sbin/claude-pin-browser-tar` (sha256 pinned) and runs it. The script takes the tar owner from `PLANUSER=` in `/etc/claude-sudo-window.conf`, refuses (exit 2, nothing written) when the tar or its folder is not owned by that account or is group/world-writable, and writes the env file (root:root 0644, temp file + rename). queue-ask stages the plan; the user runs it with gsu.

After the tar is saved again, the pin is stale: change the steps file number (new card) or ask the manager to re-stage. If the script file changes, update the sha256 in the steps file.

`tools/write-browser-tar-env` stays for a manual look at what would be written. Undo: `rm /etc/claude-setup/browser-tar.env` (the check then refuses to load, safe).

## Check as a worker
Remove the image (`podman rmi localhost/claude-browser`) and run `tools/check-comms-app-browser --setup`: expect `setup ok`, and the auto-setup line `setup: loaded image`.
