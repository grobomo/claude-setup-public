# Lesson: to restage a gsu plan, write new text; the same text is refused as "already ran" (#1323)

gsu (claude-sudo-window.sh v5) hashes the whole staged plan and runs each text once. On #249 a "restage" left the same text in place and the user typed gsu for nothing: a lost round trip.

- Restage = change the text (a new step, a dated comment line), not "leave it and ask again".
- Check refusals before the ask, not after: `modules/claude/gsu-run/check-sudo-plan-fresh.sh` compares the staged text with every past window's plan.md (no root needed). `tools/approval-queue ask`, `post` and `queue-ask` call it and post nothing for a used plan.
- How to check: run the script; exit 1 prints the window that already ran this text.

Topics: security shell-and-scripts
