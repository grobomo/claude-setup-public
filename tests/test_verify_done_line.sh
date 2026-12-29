#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #3425: the Verify comment starts with a done line (merged PR + sha).
# Sweep fixture merge of PR 7 -> board verify args -> posted comment.
exec python3 -I "$(dirname "$0")/verify_done_line.py"
