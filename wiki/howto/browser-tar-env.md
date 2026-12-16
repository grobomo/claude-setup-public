# Pin the browser image tar for workers (#715)

`tools/check-comms-app-browser` refuses to `podman load` the shared tar unless it knows the owner and the sha256 ([0076](../decisions/0076-shared-browser-tar-in-var-tmp.md)). Workers cannot write `/etc`, so the pin lives in `/etc/claude-setup/browser-tar.env` (root:root, 644). The check reads it when `BROWSER_TAR_OWNER` / `BROWSER_TAR_SHA256` are not in the environment, and refuses a file that is not root-owned or is group/world-writable.

The file is made by `tools/write-browser-tar-env` (owner read from the tar, hash computed; no names in the repo). Redo it whenever the tar is saved again.

## gsu plan (needs root; the manager asks the user)
Run as the manager: `tools/write-browser-tar-env > $H/pin.env` (H = a private temp dir), look at the two lines, then:

```
$ gsu-file pin PIN_SHA256 PIN_PATH
$ gsu-run install -d -o root -g root -m 0755 /etc/claude-setup
$ gsu-run install -o root -g root -m 0644 $GSU_FILES/pin /etc/claude-setup/browser-tar.env
$ gsu-run cmp $GSU_FILES/pin /etc/claude-setup/browser-tar.env
```

PIN_SHA256 = `sha256sum` of pin.env, PIN_PATH = its path. Undo: `rm /etc/claude-setup/browser-tar.env` (the check then refuses to load, safe).

## Check as a worker
Remove the image (`podman rmi localhost/claude-browser`) and run `tools/check-comms-app-browser --setup`: expect `setup ok`, and the auto-setup line `setup: loaded image`.
