# Lesson: a hook that guards an edit must check the file as it reads after the edit, not the edit text (#4004)
Topics: workers testing
<!-- Index: Lesson: check the file after the edit, not the edit text (#4004) -->

An Edit carries only old_string and new_string. A check on new_string alone misses an Edit that deletes the required line (new_string is empty, which looks harmless). require-memory-enforcer.py reads the file, applies the replacement in memory, and checks the result; the test case "deny Edit removing line" proves it. Reuse this for any hook that enforces a property of a whole file.
