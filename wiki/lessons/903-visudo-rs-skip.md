# Lesson: a "real tool" test can hit a different implementation

New Ubuntu runners ship sudo-rs (visudo-rs), a Rust rewrite with no `syslog` setting, so `visudo -cf` rejects our `!syslog` rule. The test showed "out: " (empty) because visudo prints errors to stderr.

**Lesson:** capture stderr (`2>&1`) when a check shows `out`. Before running a real tool in CI, check which implementation it is (`visudo --version`: "visudo version" = classic, "visudo-rs" = Rust) and skip with a stated reason when the target does not use it. The server uses classic sudo, so the check stays strict there.

Evidence: sudo-rs source, src/visudo/mod.rs prints "visudo-rs". (Not reproduced locally: the Ubuntu 26.04 image does not start on this CPU.)
