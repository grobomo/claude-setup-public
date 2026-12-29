#!/usr/bin/python3 -I
"""copy_browser_files.py ROOTFS DEST (#4094, lesson 726).

Copy Chromium (headless_shell and its directory) and only the shared
libraries it and the Playwright node driver need out of the mounted
browser image ROOTFS into DEST (DEST/chrome, DEST/lib). Run inside
`podman unshare` after `podman image mount`. The host's own glibc and
loader are used, so those libraries are left out. No readelf on the
host: DT_NEEDED is read from the ELF .dynamic section here.
"""
import os
import shutil
import struct
import sys

SKIP = ("libc.so", "libm.so", "libpthread.so", "libdl.so", "librt.so",
        "ld-linux", "libresolv.so", "libutil.so")
CHROME = "usr/lib64/chromium-browser"
LIBDIRS = ("usr/lib64", "lib64", "usr/lib64/samba", "usr/lib64/pulseaudio")


def needed(path):
    """DT_NEEDED names of a 64-bit little-endian ELF file."""
    with open(path, "rb") as f:
        d = f.read()
    if d[:4] != b"\x7fELF" or d[4] != 2 or d[5] != 1:
        return []
    phoff, = struct.unpack_from("<Q", d, 32)
    phsz, phn = struct.unpack_from("<HH", d, 54)
    dyn, loads = None, []
    for i in range(phn):
        t, _, off, va, _, fsz = struct.unpack_from("<IIQQQQ", d,
                                                   phoff + i * phsz)
        if t == 2:
            dyn = (off, fsz)
        elif t == 1:
            loads.append((va, off, fsz))
    if not dyn:
        return []
    strtab, names = None, []
    for i in range(0, dyn[1], 16):
        tag, val = struct.unpack_from("<qQ", d, dyn[0] + i)
        if tag == 0:
            break
        if tag == 5:
            strtab = val
        elif tag == 1:
            names.append(val)
    base = next((off + strtab - va for va, off, fsz in loads
                 if va <= strtab < va + fsz), None)
    if base is None:
        return []
    return [d[base + n:d.index(b"\0", base + n)].decode() for n in names]


def main(root, dest):
    os.makedirs(dest + "/lib", exist_ok=True)
    src = os.path.join(root, CHROME)
    shutil.copytree(src, dest + "/chrome", symlinks=True, dirs_exist_ok=True)
    todo = [dest + "/chrome/headless_shell"]
    todo += [os.path.join(dest, "chrome", f) for f in os.listdir(src)
             if f.endswith(".so") or ".so." in f]
    # The node driver needs libatomic; the host lacks it (lesson 726).
    todo.append(os.path.join(root, "usr/lib64/libatomic.so.1"))
    seen = set(os.listdir(dest + "/chrome"))
    while todo:
        for name in needed(todo.pop()):
            if name in seen or name.startswith(SKIP):
                continue
            seen.add(name)
            for ld in LIBDIRS:
                p = os.path.join(root, ld, name)
                if os.path.exists(p):
                    shutil.copy(p, dest + "/lib/" + name)  # follows links
                    todo.append(p)
                    break
    shutil.copy(os.path.join(root, "usr/lib64/libatomic.so.1"),
                dest + "/lib/libatomic.so.1")
    print("copied %d libraries" % len(os.listdir(dest + "/lib")))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: copy_browser_files.py ROOTFS DEST")
    main(sys.argv[1], sys.argv[2])
