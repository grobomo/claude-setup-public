# Lesson: never save state with open(path, "w"): a full disk leaves it empty (#1095)

`json.dump(x, open(state, "w"))` truncates the file BEFORE it writes. On 2026-12-17 the disk filled at 04:00, the write failed with ENOSPC, and the VPN login state file stayed at 0 bytes. Every run after that crashed in `json.load` for 4 h, so no VPN login was posted. A security alert died silently, and a systemd unit that fails on every run was not watched by any health check.

Rules:
- Save state as write NAME.tmp in the same dir, flush, fsync, `os.replace`. A full disk fails the write before the rename, so the old file stays whole. Remove the .tmp on error.
- Loading state must survive a bad file: on empty or garbage, keep it aside as NAME.bad, rebuild from the file's mtime (post only what happened after the last good write), and say so once. Move it aside only AFTER the post worked, or a failed post loses the evidence.
- Test it: monkeypatch `os.fsync` to raise `OSError(ENOSPC)`; assert the old file is byte-identical and no .tmp is left. A read-only dir is a second test, but does nothing as root.
- A unit the timer restarts shows fresh timestamps each run, so "failed for 10 min" cannot be read from systemd; the check keeps its own first-seen-failed marker.
- Other `open(..., "w")` state writes in tools/ and modules/ are still open (separate card).

Check: `grep -rn 'open(.*"w")' modules tools | grep -v tmp`.
