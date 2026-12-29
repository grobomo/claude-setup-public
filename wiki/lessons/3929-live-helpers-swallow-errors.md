# Lesson: a side-channel helper in a check must swallow its own errors and end in finally (#3929)
Topics: monitoring

Wrap every call to an optional helper (live frames) in its own try/except, and call end() in a finally, so a helper failure never changes the check result. Test it by stubbing the helper to raise.
