# 0271: Weekly file organizer: own small move-reference checker
<!-- Index: 0271 Move-reference checker: own small script, not a refactoring tool || #3973 #1728 -->
Topics: shell-and-scripts wiki-and-docs

Status: accepted 2026-12-29 (manager, on merge of PR 3582); was proposed 2026-12-28 (claude2, card #3973; manager accepts on merge).

## Context
The user asked for a weekly job that moves project files into functional folders and archives stale ones (#3973, part of #1728). A move is safe only if nothing still names the old path: code, tests, configs, systemd units, docs and wiki links.

## Options
1. A language refactoring tool (rope for Python). It only knows Python imports, not shell scripts, units or markdown.
2. A markdown link checker (mlc, go-hugo-lc). These only check markdown links, so they miss units and code.
3. The Apache Doris docs scripts (check_move.py). They read renames from a commit, but they rewrite links in md files only.
4. Our own ~170-line script: `git ls-files` plus a path-boundary regex, by file kind.

## Choice
Option 4: tools/check-move-references. It adds no new dependency (rule 6: nothing to vet), covers every file kind, and knows this repo's rules: accepted records (wiki/decisions, wiki/lessons) are frozen, gsu-file pins in wiki/queue/*.steps are root copies with hashes, and archive/INDEX.md has one line per archived path.

## Evidence
- Web search (standard) for move/link checkers found only md-scoped tools: https://github.com/becheran/mlc, https://github.com/J-Siu/go-hugo-lc, https://apache.googlesource.com/doris-website/+/refs/heads/master/check_move.py
- Reddit (community opinion, r/git via broker, PR 3582): no answer. The 3 threads read were about undo commands, Blender diffs and worktree storage; none names or discusses a tool for finding old-path references after git mv, so nothing to weigh.
