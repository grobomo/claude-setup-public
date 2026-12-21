"""Command splitter, imported from the old hook (#1758).

Loads modules/claude/continuous-work/require-task-line.py and its
helper block-sudo-probes.py by path (the file names have dashes), so
the splitter is not copied: a fix there is a fix here.
"""
import importlib.util
import os

OLD = os.path.join(os.path.dirname(os.path.realpath(__file__)),
                   "..", "..", "claude", "continuous-work")


def _load(name):
    path = os.path.join(OLD, name)
    spec = importlib.util.spec_from_file_location(
        name.replace("-", "_").removesuffix(".py"), path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


_rtl = _load("require-task-line.py")
allowed_command = _rtl.allowed_command


def segments(command):
    """The run segments of a shell command: quoted text blanked,
    split on | ; && || and newlines, empty pieces dropped."""
    text = _rtl.load("block-sudo-probes.py").shell_text(command)
    return [s.strip() for s in _rtl.SEGMENT.split(text)
            if s.strip().strip("\"'")]
