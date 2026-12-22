#!/bin/bash
# Tests for modules/deadman (#1784): unit tests, scenarios E4 (deadman-stopped-clock) and
# vps-stopped, and mutations that the tests must catch.
cd "$(dirname "$0")/.." || exit 1
fails=0
python3 -I tests/deadman/test_channels.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
python3 -I tests/deadman/test_backends.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
python3 -I tests/deadman/test_hc.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
python3 -I tests/deadman/test_webpush.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
python3 -I tests/deadman/test_subs_copy.py 2>&1 | tail -n 3
[ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails + 1))
for s in deadman-stopped-clock vps-stopped; do
    out=$(tests/harness/run-scenario "$s"); rc=$?
    echo "$s: rc=$rc $out"
    [ $rc = 77 ] && continue
    [ $rc = 0 ] || fails=$((fails + 1))
done
mut() {   # mut NAME FILE OLD NEW -- CMD...: the mutated copy must fail the command
    local name=$1; shift
    out=$(tools/run-mutation "$@" 2>&1 | head -n 1)
    echo "mutation $name: $out"
    case $out in CAUGHT*) ;; *) fails=$((fails + 1)) ;; esac
}
# 1: the channel loop stops at the first failure
mut "one failure stops the rest" modules/deadman/channels.py '            result[ch.name] = "%s: %s" % (type(e).__name__, e)' '            raise' -- python3 -I tests/deadman/test_channels.py
# 2: a plain ok ping clears the latched fail
mut "ok clears fail" modules/deadman/deadman-record 'if state == "fail":' 'if state == "ok": failed = False
        if state == "fail":' -- python3 -I tests/deadman/test_channels.py
# 3: record runs the client's command
mut "record runs the original command" modules/deadman/deadman-record '    line = sys.stdin.readline(200)  # SSH_ORIGINAL_COMMAND is deliberately ignored' '    line = sys.stdin.readline(200); os.system(os.environ.get("SSH_ORIGINAL_COMMAND", "true"))' -- python3 -I tests/deadman/test_channels.py
# 4: the threshold is 30 min -> the scenario must fail
mut "threshold 30 min" modules/deadman/deadman-check 'STALE = 35 * 60' 'STALE = 30 * 60' -- tests/harness/run-scenario deadman-stopped-clock
# 5: a group-readable secret file is accepted
mut "loose secret mode accepted" modules/deadman/channels.py 'if st.st_mode & 0o077:' 'if False:' -- python3 -I tests/deadman/test_backends.py
# 6: a retry opens a twin issue
mut "github dedupe off" modules/deadman/channels.py '            if num is None:' '            if True:' -- python3 -I tests/deadman/test_backends.py
# 7: recovered does not close
mut "recovered keeps issue open" modules/deadman/channels.py '{"state": "closed"}' '{"state": "open"}' -- python3 -I tests/deadman/test_backends.py
mut "hc alert without /fail" modules/deadman/channels.py '"/fail" if kind == "alert" else ""' '""' -- python3 -I tests/deadman/test_hc.py
mut "hc tick pings open keys" modules/deadman/channels.py 'or state != "closed" or slug in skip:' 'or state != "closed":' -- python3 -I tests/deadman/test_hc.py
mut "hc slug from key again" modules/deadman/channels.py 'return hc_slug("deadman-" + topic) if topic else hc_slug(key)' 'return hc_slug(key)' -- python3 -I tests/deadman/test_hc.py
mut "hc tick without hourly gate" modules/deadman/channels.py 'if isinstance(last, int) and 0 <= t - last < HC_TICK_EVERY:' 'if False:' -- python3 -I tests/deadman/test_hc.py
mut "hc tick skips on any open alert" modules/deadman/channels.py 'or state != "closed" or slug in skip:' 'or state != "closed" or open_keys or open_topics:' -- python3 -I tests/deadman/test_hc.py
mut "hc key not scrubbed" modules/deadman/channels.py '.replace(url, "***").replace(key, "***")' '' -- python3 -I tests/deadman/test_hc.py
mut "hc body not cut" modules/deadman/channels.py '[:HC_BODY_MAX]' '' -- python3 -I tests/deadman/test_hc.py
mut "webpush dead sub ignored" modules/deadman/channels.py 'if code in (404, 410):' 'if False:' -- python3 -I tests/deadman/test_webpush.py
mut "webpush only first sub" modules/deadman/channels.py '        if bad:' '            break
        if bad:' -- python3 -I tests/deadman/test_webpush.py
mut "webpush kind ignored" modules/deadman/channels.py 'self.TITLES.get(kind, "Deadman")' '"Deadman alert"' -- python3 -I tests/deadman/test_webpush.py
mut "webpush error swallowed" modules/deadman/channels.py '            raise RuntimeError("; ".join(bad))' '            pass' -- python3 -I tests/deadman/test_webpush.py
mut "ntfy skipped silently" modules/deadman/channels.py '            raise ValueError("ntfy channel %r removed' '            continue; raise ValueError("ntfy channel %r removed' -- python3 -I tests/deadman/test_webpush.py
mut "webpush skips secret checks" modules/deadman/channels.py 'pem = read_secret(self.key_file).encode()' 'pem = open(self.key_file).read().strip().encode()' -- python3 -I tests/deadman/test_webpush.py
mut "subs empty list accepted" modules/deadman/deadman-subs-record 'not 1 <= len(subs) <= MAX_SUBS' 'not 0 <= len(subs) <= MAX_SUBS' -- python3 -I tests/deadman/test_subs_copy.py
mut "subs http endpoint accepted" modules/deadman/deadman-subs-record 'ep.startswith("https://")' 'ep.startswith("http")' -- python3 -I tests/deadman/test_subs_copy.py
mut "subs extra fields kept" modules/deadman/deadman-subs-record 'set(s) == {"endpoint", "keys"}' 'True' -- python3 -I tests/deadman/test_subs_copy.py
mut "subs size limit off" modules/deadman/deadman-subs-record '    if len(raw) > MAX_BYTES:' '    if False:' -- python3 -I tests/deadman/test_subs_copy.py
mut "subs file mode 0644" modules/deadman/deadman-subs-record 'os.O_NOFOLLOW, 0o600)' 'os.O_NOFOLLOW, 0o644)' -- python3 -I tests/deadman/test_subs_copy.py
mut "subs tmp symlink followed" modules/deadman/deadman-subs-record '    try:
        os.unlink(tmp)
    except FileNotFoundError:
        pass
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)' '    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)' -- python3 -I tests/deadman/test_subs_copy.py
mut "sender resends unchanged" modules/deadman/send-push-subs 'if open(sent).read().strip() == digest:' 'if False:' -- python3 -I tests/deadman/test_subs_copy.py
mut "sender marks a failed send" modules/deadman/send-push-subs '    if r.returncode != 0:' '    if False:' -- python3 -I tests/deadman/test_subs_copy.py
[ $fails = 0 ] && echo "ok: deadman tests" || echo "FAIL: $fails"
exit $((fails > 0))
