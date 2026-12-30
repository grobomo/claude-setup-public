# Lesson: a file mounted read-only cannot be deleted by the box, so the time box must answer from the clock, not from the file (#4207)
Topics: security testing

Credential.expire_if_due used "the file is gone" as the sign of an expired time box. With the credential mounted :ro, os.remove raises OSError and the file stays, so that check never fires. Now expire_if_due returns true once the deadline is past, whether or not the remove worked; the host deletes the file. Rule: when a guard depends on a side effect (delete), ask what happens when the side effect is refused.
