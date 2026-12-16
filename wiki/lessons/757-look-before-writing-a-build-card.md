# Lesson: look at the module before writing a build card (#757)

**Lesson:** before you write a card to build something, list the module's folder and search the cards. The feature may already exist.

- Seen 2026-12-16: #757 asked to build a podman prune timer that #720 had already shipped in modules/monitoring/disk-monitor/. Checking the folder first would have caught it.
- Check: `ls modules/AREA/` and `gh issue list --state all --search "WORDS"` before `board add`.
