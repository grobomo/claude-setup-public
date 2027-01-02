#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4748: the 22:04 and 22:06 handoff/forgetting chats are corrections.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
M=$R/modules/claude/continuous-work/user-corrections.py
fail=0
t() { python3 -I -c '
import importlib.util,sys
s=importlib.util.spec_from_file_location("uc",sys.argv[1]);m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
sys.exit(0 if m.is_correction(sys.argv[2]) else 1)' "$M" "$1"; }
L1="we need to fix your session handoff procedure, it should pick up exactly where ypu left off. if i wasnt watching you would have lost your train of thoight between sessions"
L2="i think its concerning bc youll forget about tje app problem if you simply delegate and start working on the next item. id like there to be a tracking system of pending unresplved issues you are keeping an eye on to make sure they get done"
for L in "$L1" "$L2"; do
  if t "$L"; then echo "ok   opens case: ${L:0:30}"; else echo "FAIL ${L:0:30}"; fail=1; fi
done
if t "please check the board for you"; then echo "FAIL neutral"; fail=1; else echo "ok   neutral ignored"; fi
exit $fail
