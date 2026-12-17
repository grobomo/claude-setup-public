"""Unit tests for tools/card_images.py (#1032, #627).

Stdlib only, no network, no real gh: fetch() gets a fake gh script.
Run: python3 -I tests/test_card_images.py
(the integration side is tests/test_card_images.sh)
"""
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import card_images as ci  # noqa: E402

U = "https://github.com/o/pics/blob/main/images"
OWN = {"o"}

# Fake gh: logs its argv; a name containing "bad" fails, "empty"
# succeeds with no bytes, anything else prints PNG:NAME.
FAKE_GH = """#!/bin/sh
echo "$*" >> "$0.log"
case "$2" in
  *bad*) echo "HTTP 404" >&2; exit 1 ;;
  *empty*) exit 0 ;;
esac
printf 'PNG:%s' "${2##*/}"
"""


class Find(unittest.TestCase):
    def test_finds_image_urls_in_order(self):
        t = f"a ![x]({U}/one.png?raw=true) b ![y]({U}/two.jpg) {U}/three.jpeg"
        self.assertEqual(ci.find(t, OWN), [
            ("o/pics", "one.png"), ("o/pics", "two.jpg"),
            ("o/pics", "three.jpeg")])

    def test_other_owner_ignored(self):
        t = f"{U}/a.png https://github.com/evil/pics/blob/main/images/b.png"
        self.assertEqual(ci.find(t, OWN), [("o/pics", "a.png")])

    def test_owner_match_is_case_insensitive_on_the_set_side(self):
        self.assertEqual(ci.find(f"{U.replace('/o/', '/O/')}/a.png", OWN),
                         [("O/pics", "a.png")])

    def test_duplicates_once(self):
        t = f"{U}/a.png and again {U}/a.png?raw=true"
        self.assertEqual(ci.find(t, OWN), [("o/pics", "a.png")])

    def test_empty_owners_means_none(self):
        self.assertEqual(ci.find(f"{U}/a.png", set()), [])

    def test_no_text_and_non_images(self):
        self.assertEqual(ci.find(None, OWN), [])
        self.assertEqual(ci.find("", OWN), [])
        self.assertEqual(ci.find(f"{U}/a.gif {U}/../x.png", OWN), [])
        self.assertEqual(ci.find("https://github.com/o/pics/blob/main/"
                                 "other/a.png", OWN), [])


class Small(unittest.TestCase):
    def test_owners_of(self):
        self.assertEqual(ci.owners_of("Own/Repo", "o2/r", None, "", "bare"),
                         {"own", "o2"})
        self.assertEqual(ci.owners_of(), set())

    def test_fetch_command(self):
        self.assertEqual(
            ci.fetch_command("o/pics", "a.png"),
            'gh api repos/o/pics/contents/images/a.png'
            ' -H "Accept: application/vnd.github.raw"')


class Fetch(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.gh = os.path.join(self.tmp.name, "gh")
        with open(self.gh, "w") as f:
            f.write(FAKE_GH)
        os.chmod(self.gh, 0o755)
        self.dest = os.path.join(self.tmp.name, "out", "img")

    def calls(self):
        try:
            with open(self.gh + ".log") as f:
                return f.read().splitlines()
        except FileNotFoundError:
            return []

    def test_downloads_into_private_dest(self):
        r = ci.fetch([("o/pics", "a.png")], self.dest, gh=self.gh)
        path = os.path.join(self.dest, "a.png")
        self.assertEqual(r, [("a.png", path)])
        with open(path) as f:
            self.assertEqual(f.read(), "PNG:a.png")
        self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
        self.assertEqual(os.stat(self.dest).st_mode & 0o777, 0o700)
        self.assertEqual(self.calls(), [
            "api repos/o/pics/contents/images/a.png"
            " -H Accept: application/vnd.github.raw"])

    def test_failure_is_none_and_no_file(self):
        r = ci.fetch([("o/pics", "bad.png"), ("o/pics", "empty.png")],
                     self.dest, gh=self.gh)
        self.assertEqual(r, [("bad.png", None), ("empty.png", None)])
        self.assertEqual(os.listdir(self.dest), [])

    def test_existing_file_reused(self):
        ci.fetch([("o/pics", "a.png")], self.dest, gh=self.gh)
        r = ci.fetch([("o/pics", "a.png")], self.dest, gh=self.gh)
        self.assertEqual(r[0][1], os.path.join(self.dest, "a.png"))
        self.assertEqual(len(self.calls()), 1)

    def test_gh_as_argv_list_and_missing_gh(self):
        r = ci.fetch([("o/pics", "a.png")], self.dest, gh=["sh", self.gh])
        self.assertIsNotNone(r[0][1])
        r = ci.fetch([("o/pics", "z.png")], self.dest,
                     gh=os.path.join(self.tmp.name, "nope"))
        self.assertEqual(r, [("z.png", None)])


if __name__ == "__main__":
    unittest.main()
