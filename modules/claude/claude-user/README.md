# claude/claude-user

Makes the Unix account Claude runs as (`claude` by default): not an
admin, no sudo rule, no password, private home. Root work happens
only through gsu runs the admin approves (decision 0030). Plan:
wiki/plans/claude-unix-user.md.

## First-time steps (as the admin)

    S=create-claude-user.sh
    sudo sh $S YOUR_ADMIN_USER

Running it again only checks. It refuses (exit 1) if `claude` is in
wheel/sudo, has a sudo rule, or can write the admin's home; it shows
whether `claude` can READ the admin's home (fix: `chmod 700`).

Needs: useradd (shadow-utils), runuser or su (util-linux).
Alpine: `apk add shadow util-linux` first.

## Tests
`tests/test_create_claude_user.sh` creates accounts, so it runs only
as root in a throwaway container (CI: AlmaLinux 10, Debian 12).
