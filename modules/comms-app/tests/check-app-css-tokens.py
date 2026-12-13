#!/usr/bin/env python3
"""Check that app.css uses design tokens, not raw values (#217).

Usage: check-app-css-tokens.py ALLOW_FILE < app.css
       check-app-css-tokens.py --list < app.css   (print found keys)

Flags, outside custom-property declarations (--name:value):
  hex:#abc            any raw hex color
  font-size:VALUE     a font size that is not var(...)
  border-radius:VALUE a radius that is not var(...)
Always fine: 1em/inherit font sizes, 0 or 50% radius.

ALLOW_FILE: one key per line, then "  # reason". A key found in the
CSS but not allowed fails; an allowed key no longer found fails too
(stale), so the list only shrinks as tokens replace raw values.
Exit 0 ok, 1 findings, 2 usage.
"""
import re
import sys

HEX = re.compile(r"#[0-9a-fA-F]{3,8}\b")
DECL = re.compile(r"([-\w]+)\s*:\s*([^;{}]+)")
FREE_SIZE = {"1em", "inherit"}
FREE_RADIUS = {"0", "50%"}


def keys(css):
    """Return the sorted set of raw-value keys found in css."""
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    found = set()
    for prop, val in DECL.findall(css):
        if prop.startswith("--"):
            continue  # token definitions are where raw values belong
        val = val.strip()
        for h in HEX.findall(val):
            found.add("hex:" + h.lower())
        bare = re.sub(r"\s*!important$", "", val)
        if prop == "font-size" and not bare.startswith("var(") \
                and bare not in FREE_SIZE:
            found.add("font-size:" + bare)
        if prop == "border-radius" and not bare.startswith("var(") \
                and bare not in FREE_RADIUS:
            found.add("border-radius:" + bare)
    return found


def allowed(path):
    out = {}
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            key, _, why = line.partition("  # ")
            if not why.strip():
                print(f"{path}:{n}: no reason: {line}")
                sys.exit(2)
            out[key.strip()] = why.strip()
    return out


def main(argv):
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[2])
        return 2
    found = keys(sys.stdin.read())
    if argv[1] == "--list":
        print("\n".join(sorted(found)))
        return 0
    ok = allowed(argv[1])
    bad = sorted(found - ok.keys())
    stale = sorted(ok.keys() - found)
    for k in bad:
        print(f"raw value, use a token: {k}")
    for k in stale:
        print(f"stale allow-list entry, delete it: {k}")
    print(f"css tokens: {len(found)} raw value(s) allowed,"
          f" {len(bad)} new, {len(stale)} stale")
    return 1 if bad or stale else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
