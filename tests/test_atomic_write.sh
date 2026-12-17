#!/usr/bin/env bash
# #1102: tools/atomic_write.py write_atomic() replaces a file whole
# or not at all. The key case (W4, W5): a write that fails halfway
# (disk full) leaves the old file unchanged and no temp file behind.
# Usage: bash tests/test_atomic_write.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 -I - "$D/tools" "$T" <<'PY'
import errno, os, stat, sys
sys.path.insert(0, sys.argv[1])
import atomic_write
from atomic_write import write_atomic
T = sys.argv[2]
fails = 0


def t(name, ok, got=""):
    global fails
    print(("ok   " if ok else "FAIL ") + name + ("" if ok else f"  got: {got!r}"))
    fails += 0 if ok else 1


def read(p):
    return open(p, encoding="utf-8").read()


def left_over():
    return sorted(f for f in os.listdir(T) if f.endswith(".tmp"))


p = os.path.join(T, "state.json")
os.umask(0o022)
write_atomic(p, '{"a": 1}')
t("W1 new file has the text", read(p) == '{"a": 1}', read(p))
m = stat.S_IMODE(os.stat(p).st_mode)
t("W2 new file mode follows umask (644)", m == 0o644, oct(m))

os.chmod(p, 0o600)
write_atomic(p, "second")
m = stat.S_IMODE(os.stat(p).st_mode)
t("W3 overwrite keeps the old mode (600)", m == 0o600, oct(m))
t("W3 overwrite has the new text", read(p) == "second", read(p))

# W4: disk full after half the bytes. open(p, "w") would leave p
# empty or half; write_atomic must leave "second" untouched.
real_write = os.write
calls = []


def half_then_enospc(fd, b):
    if calls:
        raise OSError(errno.ENOSPC, "No space left on device")
    calls.append(1)
    return real_write(fd, bytes(b[:len(b) // 2]))


atomic_write.os.write = half_then_enospc
try:
    write_atomic(p, "x" * 1000)
    t("W4 disk-full write raises", False, "no error")
except OSError as e:
    t("W4 disk-full write raises ENOSPC", e.errno == errno.ENOSPC, e)
finally:
    atomic_write.os.write = real_write
t("W4 old file unchanged after failed write", read(p) == "second", read(p))
t("W4 no temp file left", left_over() == [], left_over())

# W5: fsync fails (I/O error): same promise.
real_fsync = os.fsync


def bad_fsync(fd):
    raise OSError(errno.EIO, "I/O error")


atomic_write.os.fsync = bad_fsync
try:
    write_atomic(p, "third")
    t("W5 fsync error raises", False, "no error")
except OSError:
    t("W5 fsync error raises", True)
finally:
    atomic_write.os.fsync = real_fsync
t("W5 old file unchanged", read(p) == "second", read(p))
t("W5 no temp file left", left_over() == [], left_over())

write_atomic(p, b"\x00bytes")
t("W6 bytes are written as is", open(p, "rb").read() == b"\x00bytes")

write_atomic(p, "caf\u00e9")
t("W7 str is UTF-8", open(p, "rb").read() == b"caf\xc3\xa9")

try:
    write_atomic(os.path.join(T, "no-such-dir", "f"), "x")
    t("W8 missing folder raises", False, "no error")
except FileNotFoundError:
    t("W8 missing folder raises FileNotFoundError", True)

print("FAILED" if fails else "all passed")
sys.exit(1 if fails else 0)
PY
