"""#2068: tools/tail_error.py keeps a failed command's last lines."""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
from tail_error import error_tail

TB = "Traceback (most recent call last):\n" + "".join(
    '  File "/x/tools/secretary", line %d, in m\n' % i for i in range(30)
) + "sqlite3.OperationalError: database is locked\n"


class TailError(unittest.TestCase):
    def test_short_text_kept(self):
        self.assertEqual(error_tail("boom\n"), "boom")

    def test_long_traceback_keeps_last_line(self):
        out = error_tail(TB)
        self.assertTrue(out.endswith("sqlite3.OperationalError: database is locked"))
        self.assertLessEqual(len(out), 300)
        self.assertNotIn("Traceback", out)

    def test_empty_stderr_uses_stdout(self):
        self.assertEqual(error_tail("  \n", "out line"), "out line")

    def test_all_empty(self):
        self.assertEqual(error_tail("", None), "")

    def test_char_cut_from_front(self):
        out = error_tail("x" * 500 + "END")
        self.assertEqual(len(out), 300)
        self.assertTrue(out.endswith("END"))


if __name__ == "__main__":
    unittest.main()
