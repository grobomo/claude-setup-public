#!/usr/bin/env python3
"""Tests for tools/check-retired-pair (#3029). Run: python3 -I tests/cutover/test_check_retired_pair.py
Env CHECK_RETIRED_PAIR: use a mutated copy of the tool."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("CHECK_RETIRED_PAIR") or os.path.join(HERE, "..", "..", "tools", "check-retired-pair")
LIST = "modules/claude/continuous-work/install-continuous-work.sh"


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.root, self.st = self.d + "/root", self.d + "/state"
        self.put(LIST, "install a.timer\ninstall keep-me.timer\n")
        self.put("modules/cutover/retired-parts.txt", "builds old-job\nbuilds old-tool\nreplies other-part\n")
        os.makedirs(self.st + "/cutover")
        self.word("retired")

    def put(self, rel, text=""):
        p = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w").write(text)

    def word(self, w):
        open(self.st + "/cutover/builds", "w").write(w + "\n")

    def run_check(self, *extra, pair="builds"):
        r = subprocess.run([sys.executable, "-I", TOOL, pair, "--root", self.root, "--state", self.st, *extra],
                           capture_output=True, text=True)
        return r.returncode, r.stdout + r.stderr

    def test_clean_passes(self):
        rc, out = self.run_check()
        self.assertEqual(rc, 0, out)
        self.assertIn("2 parts", out)  # only this pair's parts

    def test_installer_list_names_part(self):
        self.put(LIST, "install old-job.timer\n")
        rc, out = self.run_check()
        self.assertEqual(rc, 1)
        self.assertIn("old-job still named in installer list", out)

    def test_list_match_is_whole_word(self):
        self.put(LIST, "install old-job-report.timer\nmy-old-tool\n")
        self.assertEqual(self.run_check()[0], 0)

    def test_unit_file_and_clock_job_remain(self):
        self.put("modules/claude/continuous-work/old-job.timer")
        self.put("modules/clock/user-jobs.d/old-tool")
        rc, out = self.run_check()
        self.assertEqual(rc, 1)
        self.assertIn("old-job still exists", out)
        self.assertIn("old-tool still exists", out)

    def test_retired_marker_and_wiki_may_stay(self):
        self.put("modules/claude/continuous-work/retired-units.d/old-job")
        self.put("wiki/old-job")
        self.assertEqual(self.run_check()[0], 0)

    def test_word_not_retired(self):
        for w in ("new", "old", ""):
            self.word(w)
            rc, out = self.run_check()
            self.assertEqual(rc, 1)
            self.assertIn("not retired", out)

    def test_missing_state_fails(self):
        shutil.rmtree(self.st)
        self.assertEqual(self.run_check()[0], 1)

    def test_part_flag_and_read_only(self):
        self.put("tools/x-part")
        before = sorted(os.walk(self.d))
        rc, out = self.run_check("--part", "x-part")
        self.assertEqual(rc, 1)
        self.assertEqual(before, sorted(os.walk(self.d)))
        self.assertTrue(os.path.exists(self.root + "/tools/x-part"))

    def test_bad_pair_usage(self):
        self.assertEqual(self.run_check(pair="nope")[0], 1)  # sys.exit(str) -> 1

    def test_real_parts_file_names_pairs(self):
        repo = os.path.join(HERE, "..", "..")
        for line in open(os.path.join(repo, "modules/cutover/retired-parts.txt")):
            if line.strip() and not line.startswith("#"):
                self.assertIn(line.split()[0], ("replies", "review", "builds", "board"))


if __name__ == "__main__":
    unittest.main()
