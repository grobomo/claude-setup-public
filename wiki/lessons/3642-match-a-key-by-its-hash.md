# Lesson: a customer finds the session's key by the hash of its text, not by ssh-keygen (#3642)
Topics: wiki-and-docs security

The change line carries KEYHASH12, the first 12 hex chars of the sha256 of the stripped key text (run_change.py), not an ssh-keygen fingerprint. So the undo page hashes each authorized_keys line with sha256sum and compares. Read how an id is made in the code before writing a "find it" step.
