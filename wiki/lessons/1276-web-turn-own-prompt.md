# Lesson: an isolated turn needs its own system prompt, not the normal one (#1276)

The normal receptionist prompt says "ROUTE it", "read the files", "never say you cannot". In the tool-less web turn those lines are false or unsafe, so the web turn gets its own short prompt (WEB_PROMPT). Test the prompt text actually sent, with a mutant that swaps it back.

Topics: comms security testing
