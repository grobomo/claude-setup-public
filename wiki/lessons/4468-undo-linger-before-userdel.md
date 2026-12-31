# Lesson: an Undo box that deletes an account must first turn off its linger (#4468)
Topics: wiki-and-docs testing

A role that runs `loginctl enable-linger` keeps a user manager alive, so `userdel -r` can refuse. The Undo box must run disable-linger and terminate-user first. A text test over all roles catches later roles too (modules/vps-builder/tests/test_readme_undo_linger.sh).
