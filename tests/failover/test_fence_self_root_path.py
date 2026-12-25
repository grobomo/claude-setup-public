#!/usr/bin/env python3
"""fence-self root_owned_path refuses symlinks (#2961).

A link in a user-writable folder, named like tools/master-log and
pointing at a root-owned file, must not pass the check run as root.
No sudo: the real target is a root-owned system file.
"""
import importlib.machinery, importlib.util, os, shutil
import tempfile, unittest

ROOT = os.path.abspath(os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "modules", "failover", "fence-self")


def load():
    ld = importlib.machinery.SourceFileLoader("fence_self", SRC)
    spec = importlib.util.spec_from_loader("fence_self", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def root_file():
    """A root-owned, non-writable file reached without symlinks."""
    for d in ("/usr/bin", "/usr/sbin"):
        for n in ("env", "true", "ls"):
            p = os.path.join(d, n)
            if os.path.isfile(p) and load().root_owned_path(p):
                return p
    return None


class T(unittest.TestCase):
    def setUp(self):
        self.m = load()
        self.target = root_file()
        if not self.target:
            self.skipTest("no root-owned file without symlinks")
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp)

    def test_real_root_file_passes(self):
        self.assertTrue(self.m.root_owned_path(self.target))

    def test_symlinked_master_log_refused(self):
        tools = os.path.join(self.tmp, "tools")
        os.mkdir(tools)
        link = os.path.join(tools, "master-log")
        os.symlink(self.target, link)
        self.assertFalse(self.m.root_owned_path(link))

    def test_symlink_in_parent_refused(self):
        link = os.path.join(self.tmp, "bin")
        os.symlink(os.path.dirname(self.target), link)
        p = os.path.join(link, os.path.basename(self.target))
        self.assertFalse(self.m.root_owned_path(p))


if __name__ == "__main__":
    unittest.main()
