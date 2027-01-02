# Lesson: a Stop hook that blocks must check stop_hook_active (#4692)
Topics: testing deploy-and-services

A Stop hook that blocks until a condition holds loops forever if the condition stays false. Read stop_hook_active from the hook JSON and exit quietly when true; test both paths in a script.
