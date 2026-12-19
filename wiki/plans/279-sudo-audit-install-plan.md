# Sudo plan #279: install the fixed audit script (NOT RUN)
<!-- Index: Sudo plan: install fixed audit (#279) || written, not run -->

Status: building: the sudo run itself left (not run; code fix merged 2026-12-14; step also first line of 293.steps). A gsu run needs the user's yes. Do this
after the PR is merged, from an up-to-date main checkout.

Why: claude-sudo-window.sh is root-owned at
/usr/local/sbin/claude-sudo-window. The #279 fix (planned,
hash-checked sudoers.d installs; setuid scan files only) only
takes effect once that copy is replaced.

Fill in SHA with:
    sha256sum modules/claude/gsu-run/claude-sudo-window.sh

Plan lines (SHA and PATH are placeholders):

    $ gsu-file csw SHA /home/USER/claude-setup/modules/claude/gsu-run/claude-sudo-window.sh
    $ gsu-run install -o root -g root -m 755 $GSU_FILES/csw /usr/local/sbin/claude-sudo-window
    $ gsu-run /usr/local/sbin/claude-sudo-window status

Notes:
- The same pinned-file route as a sudoers.d install, but the
  target is /usr/local/sbin, so this plan itself does not
  trigger the sudoers.d check.
- Check afterwards: `sha256sum /usr/local/sbin/claude-sudo-window`
  equals SHA.
- Undo: re-run with the previous commit's file.

## Phases
This plan is one gsu run that needs the user's yes, so no worker card comes from it. The code fix is merged (2026-12-14); only the sudo run is left.
