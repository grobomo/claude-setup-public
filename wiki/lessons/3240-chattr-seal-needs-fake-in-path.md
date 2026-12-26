# Lesson: test a root chattr step with a fake chattr in PATH and a --root test flag (#3240)
Topics: security

A root installer can be tested without root: refuse non-root by default, add `--root` for tests, and put a fake `chattr` that logs its arguments first in PATH. Assert the exact call list, and mutate the script (for example +i on the active segment) to prove a test fails. Source: chattr(1); wiki/plans/pain-chain-rotation.md.
