# Log in claude5 on VPS2 (#319, #468)
Why: step 4-5 of wiki/plans/vps2-workers.md. Runs as claude, not root. It asks for a GitHub token (hidden), then a Claude link and code. Undo: userdel is in the plan's Undo section; tokens: revoke at github.com/settings/personal-access-tokens.

$ gsu-ask runuser -l claude -c 'cd ~/claude-setup-public && tools/login-remote-worker vps2 claude5'
