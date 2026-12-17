# Lesson: `install SRC DEST` does not create DEST's folder, so a new install prefix fails on its first file (#1052)

Card #1052 added a new approval-queue prefix, /usr/local/share/claude-guard/. The queue gate ran `install -o root -g root -m MODE FILE DEST`. GNU `install` without `-D` stops with "cannot create regular file ...: No such file or directory" when the folder is missing (tried on this machine). Earlier prefixes (/usr/local/sbin, claude-sudo-window, claude-maint) already existed, so nobody hit it. The plan would have passed review and failed only inside the user's gsu run.

Fix: the gate adds `-D` only when DEST's folder IS an allowlisted prefix, so a new prefix folder is made once and nothing deeper is ever created.

Second point from the same card: in a test file, give every "refused, nothing installed" check its own fresh dest folder. With a shared one, a mutant that breaks check A also writes the folder check B looks at, and B fails too: the mutation run then points at the wrong check.

Check: for a new `file-prefix` line, ask "does this folder exist on the server today?" (`ls -ld FOLDER`); and read the full output of a mutant, not just the CAUGHT line.
