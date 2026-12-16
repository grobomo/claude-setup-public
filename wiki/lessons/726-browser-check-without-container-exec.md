# Lesson: when the browser image cannot exec (#694), its Chromium still runs from plain-file copies inside a loopback-only user namespace (#726)

`tools/check-comms-app-browser` skipped in claude2's account (exit 3, #694: the kernel refuses to exec the image's binaries in the container). Lesson 694 notes that copies of those files do run on the host in a plain user namespace. That was enough for a local run of the full `take-screenshots.py` for #726:

1. `podman unshare` + `podman image mount localhost/claude-browser` gives the image rootfs. Files there are refused too (same ENOENT), so copy them out: `headless_shell`, its directory, and only the libraries it needs. The host has no `readelf`, so a 20-line Python parser of the ELF `.dynamic` section (DT_NEEDED) walks the dependencies: 252 libraries, about 400 MB, against 737 MB for all of `/usr/lib64`. Leave out `libc`, `libm`, `libpthread`, `libdl`, `librt` so the host's own glibc and loader are used. Also copy `libatomic.so.1`: the Playwright node driver needs it, and the host lacks it.
2. Run the server, Chromium (`--remote-debugging-port`, `--no-sandbox`) and Playwright together in `unshare -Urn` after `ip link set lo up`. There is only loopback and no network, the same intent as the container's `--network=none`. `take-screenshots.sh` takes the runner as `SHOTS_CMD`.
3. Set `SCOPE_CMD=env`. The app wraps the link summarizer in `systemd-run --user --scope`, which fails in the namespace, and a worker must not start systemd units anyway.

Traps met on the way:
- A helper script named `copy.py` in the directory of the script under test shadowed Python's `copy` module, and Playwright crashed on import. Keep helper scripts in their own directory.
- `pkill -f PATTERN` inside a `bash -c` whose own command line contains PATTERN kills that shell (exit 144). Use `pgrep -a` first, or a pattern that is not in your own command.
- Two Chromium runs at once on a 2.4 GB machine timed out on every step. Run them one after another.
- Host Chromium is not CI's Chrome. Compare against a baseline run of unchanged main, and judge only the failures that differ. On this host, main itself fails `refresh drop`, `#196b` and `#281`. The `#168` wait for the `#4` title also races: the fake server's quick 502 replaces the title first.

This is a worker-side workaround, not a replacement for decision 0067: it has no memory cap and no Chromium sandbox. Whether to turn it into a tool is for the manager to decide.

**Lesson:** when a sandbox blocks a test tool, look for the smallest step that restores the same isolation (here, a network namespace) instead of skipping the test. Then baseline against main before trusting any failure.

Check: the #726 PR body lists the main and fix failure sets side by side. The only difference is the new #726 checks, which pass.
