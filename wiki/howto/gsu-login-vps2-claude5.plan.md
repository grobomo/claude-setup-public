# Log in claude5 on VPS2 (#319, #468)
<!-- Index: gsu plan for claude5 (#468) || login of the VPS2 worker, see login-remote-worker -->
Why: step 4-5 of wiki/plans/vps2-workers.md. Runs as claude, not root. First: deploy-fleet has run (the vps_remote_workers role installs the login scripts on VPS2); if not, the tool stops with "run deploy-fleet". It asks for a GitHub token (hidden), then a Claude link and code. Undo: userdel is in the plan's Undo section; tokens: revoke at github.com/settings/personal-access-tokens.

$ gsu-ask runuser -l claude -c 'cd ~/claude-setup && tools/login-remote-worker vps2 claude5'
