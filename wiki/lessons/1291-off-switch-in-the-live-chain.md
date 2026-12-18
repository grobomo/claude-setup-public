# Lesson: put an off switch where the live run actually passes, and check which installer owns a unit before documenting its uninstall (#1291)

Topics: workers deploy-and-services

The UX walker plan put the card cap in `file-ux-cards.py` and the uninstall in `install-role-agents.sh --uninstall`. Reading the code (before #1315) showed the timer ran `trigger-role-agent.py ux`, which piped to `file-role-cards.py`, not `file-ux-cards.py`, and the ux units are installed (and removed, `undo`) by `install-continuous-work.sh`. A switch only in the planned filer would have done nothing live, and the README would have named an uninstall that leaves the timer running.

- Reuse: before adding a kill switch, trace the unit's ExecStart down to the call that does the harm, and put the check on that path (here the trigger: skip, or skip the filer).
- Gotcha: plans name files from memory; grep the installers for the unit name (`grep -rn ux-walk-trigger modules/*/*/install*`) before you write "uninstall with X".
