#!/usr/bin/env python3
"""block-sudo-probes.py - Claude Code PreToolUse hook (Bash).

Blocks sudo calls that run no real command: `sudo true`, `sudo -n true`,
`sudo -v`, `sudo -l`, `sudo -nv`. Claude used these to check whether a
gsu run was open. They are not in the sudo plan, so the window
audit flags them and raises an alert (wiki/lessons.md, lesson 18).
Check the window without sudo instead: test -e /run/claude-sudo-window

Also blocks a bare `sudo -u claudeN ...` (workers claude2..9):
also when the user is a shell variable (-u $w, -u "$w", -u ${w},
--user=$w). Worker commands go through tools/as-worker USER STEP CMD (or
tools/as-claude2 STEP CMD), which logs each step for the audit
(decision 0040, #107, #262).

Input: hook JSON on stdin. Exit 2 = block; stderr is shown to Claude.
Exit 0 = allow. Any parse error allows (never break normal work).
"""
import json
import re
import sys

# sudo in COMMAND position (not as an argument, e.g. `grep -i sudo`),
# then only option flags, then nothing, or a no-op command.
PROBE = re.compile(
    r"(?:^|[;&|(`\n]|(?<![\w-])(?:if|then|else|elif|do|while|until"
    r"|time|exec|command|nohup|!)(?=\s))"  # a command starts here
    r"\s*(?:\w+=\S*\s+)*"                # optional VAR=value prefixes
    r"sudo(?![\w.-])"                    # the word sudo
    r"(?:\s+-[A-Za-z]+)*"                # flags only (-n, -v, -l, -nv)
    r"(?:\s+(?:/usr)?(?:/bin/)?(?:true|:))?"  # optional no-op command
    r"(?:\s*[0-9&]?>>?&?\s*[^\s;&|)`]+)*"  # optional redirects
    r"\s*(?=$|[;&|)`\n])"                # then end of this command
)

MSG = ("BLOCKED: sudo probe (runs no real command). The gsu run "
       "audit flags every unplanned sudo call. Check the window without "
       "sudo: test -e /run/claude-sudo-window && echo open. "
       "See wiki/lessons.md lesson 18.")

# sudo in command position, then the rest of that command.
SUDO_CMD = re.compile(
    r"(?:^|[;&|(`\n]|(?<![\w-])(?:if|then|else|elif|do|while|until"
    r"|time|exec|command|nohup|!)(?=\s))"
    r"\s*(?:\w+=\S*\s+)*sudo(?![\w.-])([^;&|)`\n]*)")
# -u claude3, -iu claude3, -uclaude3, --user=claude3, --user claude3
AS_CLAUDE2 = re.compile(
    r"(?:^|\s)(?:-[A-Za-z]*u\s*|--user(?:=|\s+))claude[2-9](?![\w.-])")

# -u $w, -u ${w}, --user=$w, -u claude$n: a shell variable anywhere in
# the user token may hold a worker name.
# shell_text blanks "..." so -u "$w" shows as -u " (quote, then end of
# line): treat any double-quoted user value like a variable (-u "x" is
# rare, and the quotes could hide a worker name too).
VAR_USER = re.compile(
    r"(?:^|\s)(?:-[A-Za-z]*u\s*|--user(?:=|\s+))(?:[^\s\"]*\$|\"$)")

MSG2 = ("BLOCKED: bare sudo -u to a worker. Run it as "
        "tools/as-worker USER STEP CMD... so the step is logged and "
        "the audit can match it (decision 0040, #107, #262).")


# Text the shell never runs: quoted heredoc bodies (<<'EOF' ... EOF)
# and single-quoted strings. Docs often quote `sudo -n true`.
HEREDOC = re.compile(r"<<-?\s*(['\"])(\w+)\1[^\n]*\n.*?\n\s*\2[ \t]*(?=\n|$)",
                     re.S)
SQUOTE = re.compile(r"'[^']*'")
# Unquoted heredoc bodies and double-quoted strings are data too, except
# the `...` and $(...) parts inside them: those run. Keep only those.
UHEREDOC = re.compile(r"(<<-?\s*(\w+)[^\n]*\n)(.*?\n)(\s*\2[ \t]*(?=\n|$))",
                      re.S)
DQUOTE = re.compile(r'"(?:[^"\\]|\\.)*"', re.S)
SUBST = re.compile(r"`[^`]*`|\$\([^)]*\)")


def keep_substitutions(text):
    return "\n".join(SUBST.findall(text))


def shell_text(command):
    """The command with non-run text (quoted strings, heredoc
    bodies) blanked out, keeping $(...) and backticks."""
    text = HEREDOC.sub("<<HEREDOC", command)
    text = UHEREDOC.sub(
        lambda m: m.group(1) + keep_substitutions(m.group(3)) + "\n"
        + m.group(4), text)
    text = SQUOTE.sub("''", text)
    text = DQUOTE.sub(
        lambda m: '"\n' + keep_substitutions(m.group(0)) + '\n"', text)
    return text


def is_probe(command):
    return bool(PROBE.search(shell_text(command)))


def is_bare_claude2(command):
    return any(AS_CLAUDE2.search(m.group(1)) or VAR_USER.search(m.group(1))
               for m in SUDO_CMD.finditer(shell_text(command)))


def main():
    try:
        data = json.load(sys.stdin)
        cmd = data.get("tool_input", {}).get("command", "")
    except Exception:
        return 0
    if isinstance(cmd, str) and is_probe(cmd):
        print(MSG, file=sys.stderr)
        return 2
    if isinstance(cmd, str) and is_bare_claude2(cmd):
        print(MSG2, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
