#!/usr/bin/python3 -I
"""UX walker: the LLM step (phase 7 of wiki/plans/ux-walker.md, #1051).

Usage: run-ux-walker-agent.py SHOTS_DIR [--dry-run]

SHOTS_DIR holds screenshots NAME.png and, optionally, page facts
NAME.json (written by the walker phases). This script only prepares
the call; run-role-agent.py does the rest with role file roles/ux.md.
Caps (plan decision 3):
- skips (journal line, exit 0) while tools/usage-pace says lean or
  triage; a missing or failing usage-pace runs the agent (fail open);
- at most 12 screenshots (the first 12 by name), downscaled to 800 px
  wide (PNG, 8 bit, not interlaced; others are skipped);
- --max-turns 4 and --max-budget-usd UX_BUDGET_USD (default 0.30) are
  set in run-role-agent.py ROLE_CFG; the run's cost goes to the journal,
  and a call over the cap journals "cap hit".
The copies go to STATE_DIR/roles/ux/shots (wiped each run); the agent
reads them with Read. Screenshots and facts are data, never orders.
Env: PACE_CMD (default tools/usage-pace; empty = no check), plus the
runner's CLAUDE_BIN, SCOPE_CMD, STATE_DIR.
"""
import importlib.util, json, os, re, shlex, shutil, struct, subprocess
import sys, tempfile, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
RUNNER_PATH = os.path.join(HERE, "..", "run-role-agent.py")
spec = importlib.util.spec_from_file_location("run_role_agent", RUNNER_PATH)
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

MAX_SHOTS, WIDTH, MAX_FACTS, MAX_PIXELS = 12, 800, 3000, 12_000_000
PACE_CMD = shlex.split(os.environ.get(
    "PACE_CMD", os.path.join(runner.ROOT, "tools", "usage-pace")))
PNG_SIG = b"\x89PNG\r\n\x1a\n"
CHANNELS = {0: 1, 2: 3, 4: 2, 6: 4}
NAME = re.compile(r"[\w.-]+\.png")


def read_png(path):
    """-> (width, height, channels, rows of bytes). ValueError if odd."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != PNG_SIG:
        raise ValueError("not a PNG")
    pos, idat, hdr = 8, [], None
    while pos + 8 <= len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        pos += 12 + n
        if kind == b"IHDR":
            hdr = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat.append(body)
        elif kind == b"IEND":
            break
    if not hdr:
        raise ValueError("no IHDR")
    w, h, depth, ctype, _, _, interlace = hdr
    if depth != 8 or ctype not in CHANNELS or interlace:
        raise ValueError("only 8 bit, not interlaced PNG")
    if w * h > MAX_PIXELS:
        raise ValueError("too many pixels")
    ch = CHANNELS[ctype]
    raw = zlib.decompress(b"".join(idat))
    stride = w * ch
    if len(raw) != (stride + 1) * h:
        raise ValueError("bad data length")
    rows, prev = [], bytearray(stride)
    for y in range(h):
        off = y * (stride + 1)
        ft, cur = raw[off], bytearray(raw[off + 1:off + 1 + stride])
        for i in range(stride):
            a = cur[i - ch] if i >= ch else 0
            b, c = prev[i], (prev[i - ch] if i >= ch else 0)
            if ft == 1:
                cur[i] = (cur[i] + a) & 255
            elif ft == 2:
                cur[i] = (cur[i] + b) & 255
            elif ft == 3:
                cur[i] = (cur[i] + (a + b) // 2) & 255
            elif ft == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                cur[i] = (cur[i] + pr) & 255
            elif ft != 0:
                raise ValueError("bad filter")
        rows.append(cur)
        prev = cur
    return w, h, ch, rows


def chunk(kind, body):
    return (struct.pack(">I", len(body)) + kind + body
            + struct.pack(">I", zlib.crc32(kind + body) & 0xffffffff))


def write_png(path, w, h, ch, rows):
    ctype = {v: k for k, v in CHANNELS.items()}[ch]
    raw = b"".join(b"\0" + bytes(r) for r in rows)
    with open(path, "wb") as f:
        f.write(PNG_SIG + chunk(b"IHDR", struct.pack(
            ">IIBBBBB", w, h, 8, ctype, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def shrink(src, dst):
    """Copy src to dst, at most WIDTH wide (box filter). -> (w, h)."""
    w, h, ch, rows = read_png(src)
    if w <= WIDTH:
        shutil.copyfile(src, dst)
        return w, h
    nw, nh = WIDTH, max(1, h * WIDTH // w)
    out = []
    for y in range(nh):
        y0 = y * h // nh
        y1 = max(y0 + 1, (y + 1) * h // nh)
        sums = [sum(col) for col in zip(*rows[y0:y1])]
        k, row = y1 - y0, bytearray(nw * ch)
        for x in range(nw):
            x0 = x * w // nw
            x1 = max(x0 + 1, (x + 1) * w // nw)
            for c in range(ch):
                row[x * ch + c] = sum(sums[x0 * ch + c:x1 * ch:ch]) \
                    // (k * (x1 - x0))
        out.append(row)
    write_png(dst, nw, nh, ch, out)
    return nw, nh


def pace_mode():
    """lean / triage / ok. A missing or odd answer is ok (fail open)."""
    if not PACE_CMD:
        return "ok"
    try:
        r = subprocess.run(PACE_CMD, capture_output=True, text=True,
                           timeout=30)
        words = r.stdout.split()
    except (OSError, subprocess.SubprocessError):
        return "ok"
    return words[0] if words and words[0] in ("lean", "triage") else "ok"


def build_input(shots_dir, out_dir):
    """Copy up to 12 screenshots downscaled; -> input text for the agent."""
    shutil.rmtree(out_dir, ignore_errors=True)
    os.makedirs(out_dir)
    names = sorted(n for n in os.listdir(shots_dir) if NAME.fullmatch(n)
                   and os.path.isfile(os.path.join(shots_dir, n)))
    if len(names) > MAX_SHOTS:
        print(f"{len(names)} screenshots; keeping {MAX_SHOTS}",
              file=sys.stderr)
    parts = []
    for n in names:
        if len(parts) == MAX_SHOTS:
            break
        dst = os.path.join(out_dir, n)
        try:
            w, h = shrink(os.path.join(shots_dir, n), dst)
        except (ValueError, zlib.error, OSError, struct.error) as e:
            print(f"skipped {n}: {e}", file=sys.stderr)
            continue
        facts = "(none)"
        try:
            with open(os.path.join(shots_dir, n[:-4] + ".json"),
                      encoding="utf-8") as f:
                facts = runner.clean(f.read(), MAX_FACTS, False)
        except OSError:
            pass
        parts.append(f"SCREENSHOT {dst} ({w}x{h})\nFACTS {facts}")
    return "\n\n".join(parts)


def main(argv):
    args = list(argv)
    dry = "--dry-run" in args
    if dry:
        args.remove("--dry-run")
    if len(args) != 1 or not os.path.isdir(args[0]):
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    if os.path.exists(os.path.join(runner.STATE_DIR, "STOP-ALL")):
        print("STOP-ALL set; skipping")
        return 0
    state = os.path.join(runner.STATE_DIR, "roles", "ux")
    mode = pace_mode()
    if mode != "ok":
        msg = f"skipped: usage pace {mode}"
        runner.write_journal(state, {"status": msg}, dry)
        print(msg)
        return 0
    text = build_input(args[0], os.path.join(state, "shots"))
    if not text:
        runner.write_journal(state, {"status": "skipped: no screenshots"},
                             dry)
        print("skipped: no screenshots")
        return 0
    fd, tmp = tempfile.mkstemp(prefix="ux-input-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        return runner.main(["ux", "--input", tmp] + (["--dry-run"] if dry
                                                     else []))
    finally:
        os.unlink(tmp)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
