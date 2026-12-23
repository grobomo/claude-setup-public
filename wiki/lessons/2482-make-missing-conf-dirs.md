# Lesson: an installer that writes into /etc/X.d must create X.d when missing, because a fresh host may not ship it (#2482)
Topics: pain
On the host, /etc/sysusers.d did not exist, so the pain-inputs installer failed at its first write and the pain responder restart-looped with status 216 (part of #1728). Tests had always pre-made the dirs, so they never saw it. Fix: `install -d -m 0755` each conf dir that is missing, after refusing a symlink there. Test with dirs that do not exist yet, not only with ready ones.
