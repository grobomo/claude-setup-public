# Lesson: a guard that refuses a message must have a supported retire path, or the caller silently drops alerts (#1014)

The health runner treated the secretary's "would hide the open question" refusal as "skip and mark done" (#804). That stopped a per-minute retry, but the alert was lost 142 times in 24 h. When a guard protects state that the new event makes stale (a test ask for a check that now fails), use the guard's own override (`say --withdraw`) instead of skipping.

**Lesson:** a refusal is not a result. Decide whether the thing it protects is still true; if not, retire it the supported way and send.
