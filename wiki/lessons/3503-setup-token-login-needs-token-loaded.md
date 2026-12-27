# Lesson: a setup-token login looks LOGGED OUT unless the token is loaded (#3503)
Topics: workers security

A worker whose Claude login is only a setup-token (~/.config/claude-setup/claude-oauth-token, exported by one ~/.bash_profile line) reports loggedIn false to a plain `claude auth status` run through as-worker: no login shell, so no token. The token inventory therefore raised a false LOGGED OUT. Fix: the worker command loads the file into CLAUDE_CODE_OAUTH_TOKEN inside the worker's own shell (the value never reaches the checker) and prints the file mtime; the token lasts 365 days from then, so that is the expiry. A test fake must be logged in only when the variable is set, or a mutation that drops the load survives.
