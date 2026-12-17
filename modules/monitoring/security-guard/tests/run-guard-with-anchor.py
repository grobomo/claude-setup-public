"""Test helper: run check-security-drift.py with another anchor file.

Usage: run-guard-with-anchor.py ANCHOR_FILE ANCHOR_UID GUARD_ARGS...
The production guard has no env var for these two values (#1053), so
tests set the module constants here instead.
"""
import importlib.util, os, sys

d = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
spec = importlib.util.spec_from_file_location(
    "guard", os.path.join(d, "check-security-drift.py"))
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
g.ANCHOR_FILE = sys.argv[1]
g.ANCHOR_UID = int(sys.argv[2])
sys.exit(g.main(sys.argv[3:]))
