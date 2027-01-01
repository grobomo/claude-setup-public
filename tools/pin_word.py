"""dl-308ff39a, #4763: the one rule for the word "pin" (renamed "assign",
dl-54d53368). Used by tools/secretary (no_pin_word: a manager post is
refused) and tools/route-merge-green-prs (a PR whose How to test holds
the word is sent back before merge, so the later board verify post is
never the first place it is seen).

Quoted evidence is stripped first: fenced blocks, lines starting with
'>', `code` and "double quotes". Whole words only, so a hyphenated key
such as pin-sha-N passes."""
import re

PIN_WORD = re.compile(r"(?<![\w-])(pin|pinned|unpin)(?![\w-])", re.I)  # retired-ok


def has_pin_word(text):
    t = re.sub(r"```.*?(```|\Z)", " ", text or "", flags=re.S)
    t = "\n".join(x for x in t.splitlines() if not x.lstrip().startswith(">"))
    t = re.sub(r"`[^`\n]*`", " ", t)
    t = re.sub(r'"[^"\n]*"', " ", t)
    return bool(PIN_WORD.search(t))  # retired-ok
