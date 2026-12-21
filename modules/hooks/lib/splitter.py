"""splitter.py - the command splitter, imported from the old hook (#1758).

modules/claude/continuous-work/require-task-line.py owns the splitter
(shell_text blanks quotes and heredocs, SEGMENT splits on | ; && || and
newlines, allowed_command checks every segment). It is loaded by path,
never copied, so a fix there reaches the dispatcher (plan Phase 4,
"Reuse"). The file name has hyphens, so a plain import cannot name it.
"""
import importlib.util
import os

OLD = os.path.join(
    os.path.dirname(os.path.realpath(__file__)), "..", "..", "claude",
    "continuous-work", "require-task-line.py")


def _load():
    spec = importlib.util.spec_from_file_location(
        "require_task_line", os.path.realpath(OLD))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


_old = _load()
SEGMENT = _old.SEGMENT


def read_only(command):
    """True when every segment of command is a read-only or card-picking
    command (the old hook's ALLOWED list) or cd."""
    return _old.allowed_command(command)
