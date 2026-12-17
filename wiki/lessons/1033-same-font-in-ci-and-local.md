# Lesson: layout checks only agree between machines if the font file is the same (#1033)

`sans-serif` is not one font: CI (Ubuntu) and the local browser image pick different ones, so text wraps differently and a "title on one line" or "grid top" check passes in one place and fails in the other. Ship one font file with the tests and force it on every page, and print the font in the log.

**Lesson:** when a browser check differs between two machines, suspect fonts before logic. Remove the variable (a shipped font loaded from a data: URI, via an init script so it is there before the first paint) instead of matching two machines' system packages.

**Lesson:** a test that cannot run the browser here (#694) can still pin the parts around it: the font hash, the injected script, the opt-out, the wiring.

Not verified here: the local browser check is skipped in this account (#694), so the effect on PR 764's head was not run; CI on this PR is the first real run.
