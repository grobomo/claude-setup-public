## Plan

## Live check:
Allowed (one per line): curl -s http://127.0.0.1:PORT/PATH, grep -q TEXT FILE, test -f FILE, bash tests/X.sh, python3 -I tests/X.py (python3 only for tests/).
<!-- Lines deploy-main runs after the merge (#1139), one per
line, no shell characters. Allowed: curl -s to 127.0.0.1 or
localhost, grep -q TEXT FILE, test -f FILE, bash tests/X.sh,
python3 -I tests/X.py. Nothing to check: delete this section. -->

## How to test
1.
Tap ok if it works, problem if not.
