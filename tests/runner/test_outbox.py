"""Tests for modules/runner/outbox.py (#1770). Run: python3 -I tests/runner/test_outbox.py"""
import importlib.util
import json
import os
import stat
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
P = os.path.join(HERE, "..", "..", "modules", "runner", "outbox.py")
spec = importlib.util.spec_from_file_location("outbox", os.environ.get("OUTBOX_PATH", P))
outbox = importlib.util.module_from_spec(spec)
spec.loader.exec_module(outbox)


def M(task, step, text):
    return "%s\n\n<!-- outbox:%s__%s -->" % (text, task, step)


class Kill(BaseException):
    """A process death: nothing after it runs."""


class FakeGh:
    """Stateful fake: remembers what was posted."""
    def __init__(self, die=None):
        self.posted, self.die = [], die

    def post(self, text):
        if self.die == "before":
            raise Kill()
        self.posted.append(text)
        if self.die == "after":
            raise Kill()

    def lookup(self, text):
        return text in self.posted


class T(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d = tmp.name
        self.gh = FakeGh()

    def send(self, task="t1", step="reply", text="hello", gh=None):
        gh = gh or self.gh
        return outbox.send(self.d, task, step, text, gh.post, gh.lookup)

    def test_retried_step_posts_once(self):
        self.assertEqual(self.send(), "posted")
        self.assertEqual(self.send(), "already")
        self.assertEqual(self.send(), "already")
        self.assertEqual(self.gh.posted, [M("t1", "reply", "hello")])
        self.assertEqual(outbox.state(self.d, "t1", "reply"), "sent")

    def test_kill_between_intent_and_post(self):
        gh = FakeGh(die="before")
        with self.assertRaises(Kill):
            self.send(gh=gh)
        self.assertEqual(outbox.state(self.d, "t1", "reply"), "intent")
        self.assertEqual(gh.posted, [])
        gh.die = None
        self.assertEqual(self.send(gh=gh), "posted")
        self.assertEqual(self.send(gh=gh), "already")
        self.assertEqual(gh.posted, [M("t1", "reply", "hello")])

    def test_kill_between_post_and_mark(self):
        gh = FakeGh(die="after")
        with self.assertRaises(Kill):
            self.send(gh=gh)
        self.assertEqual(outbox.state(self.d, "t1", "reply"), "intent")
        self.assertEqual(gh.posted, [M("t1", "reply", "hello")])
        gh.die = None
        self.assertEqual(self.send(gh=gh), "found")  # lookup saw it, no second post
        self.assertEqual(gh.posted, [M("t1", "reply", "hello")])
        self.assertEqual(outbox.state(self.d, "t1", "reply"), "sent")

    def test_lookup_failure_does_not_post(self):
        def bad(text):
            raise RuntimeError("gh down")
        with self.assertRaises(RuntimeError):
            outbox.send(self.d, "t1", "reply", "hello", self.gh.post, bad)
        self.assertEqual(self.gh.posted, [])
        self.assertEqual(outbox.state(self.d, "t1", "reply"), "intent")

    def test_key_separates_steps_and_tasks(self):
        self.send(step="reply")
        self.send(step="close", text="bye")
        self.send(task="t2", step="reply")
        self.assertEqual(self.gh.posted, [M("t1", "reply", "hello"), M("t1", "close", "bye"), M("t2", "reply", "hello")])
        self.assertEqual(sorted(os.listdir(self.d)),
                         ["t1__close.json", "t1__reply.json", "t2__reply.json"])

    def test_same_key_other_text_refused(self):
        self.send()
        with self.assertRaises(outbox.OutboxError):
            self.send(text="different")
        self.assertEqual(self.gh.posted, [M("t1", "reply", "hello")])

    def test_bad_key_parts(self):
        for t, s in (("", "a"), ("a", ""), ("../x", "a"), ("a", "b/c"), ("a b", "c")):
            with self.assertRaises(outbox.OutboxError):
                outbox.make_key(t, s)

    def test_gh_target_argv_and_marker_lookup(self):
        fake = os.path.join(self.d, "gh")
        log = os.path.join(self.d, "argv.log")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\necho \"$@\" >> %s\n"
                    "if [ \"$2\" = view ]; then cat %s/comments.json; fi\n" % (log, self.d))
        os.chmod(fake, os.stat(fake).st_mode | stat.S_IXUSR)
        post, lookup = outbox.gh_target("o/r", 5, gh=fake)
        with open(os.path.join(self.d, "comments.json"), "w") as f:
            f.write('{"comments": []}')
        body = "hi\n\n<!-- outbox:t__s -->"
        self.assertFalse(lookup(body))
        post(body)
        with open(log) as f:
            line = [l for l in f.read().splitlines() if " comment " in l][0]
        self.assertTrue(line.startswith("issue comment 5 --repo o/r --body [L4 outbox] hi"))
        with open(os.path.join(self.d, "comments.json"), "w") as f:
            json.dump({"comments": [{"body": "[L4 outbox] " + body}]}, f)
        self.assertTrue(lookup(body))
        self.assertFalse(lookup("other"))


if __name__ == "__main__":
    unittest.main()
