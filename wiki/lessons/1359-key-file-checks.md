# Lesson: check a secret file with "not a symlink, mode & 077 == 0, no .git above it" before copying it (#1359)

Topics: security shell-and-scripts

- What: `install-cloud-leaf-cert.sh` refuses a key that is a symlink (`[ -L ]` before `[ -f ]`, since `-f` follows links), has any group/other bit (`(8#$mode & 8#077) == 0`), or sits below a `.git` file or dir (walk up from `pwd -P`; works without git installed and for worktrees, whose `.git` is a file).
- Why: each catches a real leak path: a link points the copy at another file, a readable mode lets other users read it, a work tree gets it committed.
- Check: tests build a throwaway CA with openssl in a temp dir and assert each refusal leaves no key in the dest.
