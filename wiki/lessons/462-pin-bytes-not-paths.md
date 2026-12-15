# Lesson: a file step pins bytes at the ref, not a path (#462)

- Check: the steps file carries SRC, DEST and SHA256; the tool hashes the blob at origin/main (`git show REF:SRC`), not the working tree, and refuses on a mismatch.
- Why: a path can be edited after review; a hash read from the reviewed ref cannot. Limit WHERE (DEST prefixes in the allowlist) and WHAT (the hash) separately.
- **Lesson:** when a tool installs files as root, validate every field (SRC, DEST, hash, no `..`) before it reaches a command, and prove each refusal with a test plus a mutation that removes the check.
