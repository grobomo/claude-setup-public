# Lesson: a workaround that lives only in a lesson is not used; build it into the tool that skips (#4094)
Topics: testing comms-app

Lesson 726 showed on 2026-12-16 that the browser image's Chromium runs from plain-file copies in a user namespace. `tools/check-comms-app-browser` still exited 3 ("skipped") on the same failure for 13 more days, and PR 3583 relied on CI for every browser fix (RCA 0049). Built in (#4094), the fallback ran the real check in claude2's account in 14 s.

Traps met:
- Chromium as root in `unshare -Urn` refuses to start without `--no-sandbox` (crbug.com/638180 in its own error line).
- The DT_NEEDED walk must also look in `/usr/lib64/samba` and `/usr/lib64/pulseaudio`: Chromium needs `liblibcli-lsa3-private-samba.so`.
- Copying the whole clone copied 18 nested `.wt*` worktrees too, and with the 400 MB of browser files the shared disk ran full. Check `df` before a big temp copy.

**Lesson:** when a tool's answer to a missing capability is "skipped, say so", look for a known workaround and put it in the tool. A skip that is legal hides its cost, which shows only across many runs.

Check: `bash tests/test_browser_check_no_exec_skip.sh` passes; a mutation that restores the skip is CAUGHT.
