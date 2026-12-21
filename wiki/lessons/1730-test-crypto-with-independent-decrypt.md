# Lesson: test hand-written crypto with a second, independent implementation, and say when the library is missing (#1730)
Topics: comms-app testing

The dev host had no python3-cryptography, so the Web Push encryption could not run here. The tests split in two: the logic (what is sent, when, how often) takes an injected sender and runs anywhere; the crypto test decrypts what the sender posted with separate code written from RFC 8291, and skips with a printed line when the library is missing. A skip must be named in the PR as unproven, not counted as a pass.

Check: `python3 -I modules/comms-app/tests/test_deadline_push.py` prints "skip crypto round trip" or the PASS lines for it.
