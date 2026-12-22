# Lesson: when a second host must send the same signed message, import the one implementation instead of copying the crypto (#2067)
Topics: security testing

The deadman on the VPS needed the same Web Push that the comms app sends. Copying `encrypt()` and `vapid_headers()` would have left two copies to keep in step; one fix (a key format, a header) would reach only one. `channels.py` adds the comms-app folder to `sys.path` and imports `deadline_push`. The test still decrypts with its own code written from RFC 8291, so a shared bug in the one implementation is caught (lesson 1730).

Check: `grep -n "import deadline_push" modules/deadman/channels.py` finds the import, and `grep -c HKDF modules/deadman/channels.py` prints 0.
