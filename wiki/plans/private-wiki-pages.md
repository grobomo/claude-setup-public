# Plan: private wiki pages (#69 part 2, option c)
<!-- Index: Private wiki pages (#69 part 2) || done -->

Status: done 2026-12-08 (steps 1-5, decision 0032). Open, waiting on user: whether to rewrite public history (#69; not planned). User chose b+c on #69: "make the
gaps private and I'll access the private wiki over wireguard or ssh
tunnel. There are no IPs leaked now but one day there might be".

## Rule: what is private
Public pages describe finished, general setups anyone can copy.
Private pages hold THIS server's state and open findings:
- the server changelog (exact packages, ports, users, alerts, and
  every change to this server);
- scan results and their triage (which checks still fail here);
- any future page that lists open gaps of this server.
Mixed pages (lessons, plans, decisions) stay public; the nightly
review moves server-specific gap detail out of them.

## Pages that move now
1. wiki/server-changelog.md
2. wiki/plans/cis-scan-triage.md
(Survey 2026-12-08: grep for gap/risk/attack/fail words over 89
pages; the rest are general how-tos, plans or lessons.)

## Steps
1. Private folder: ~/claude-setup-private/wiki/ -> private repo
   wiki/. Pushed by save-personal-configs.py (SNAPSHOT_WIKI_ROOT,
   like client/): commit_folder() changes only wiki/, so images/
   (sketches, only on GitHub) and server/ stay. NOT
   push-folder-to-github.py: it replaces the whole tree.
   Scan: secrets only (keys, tokens); IPs and names are allowed
   here, which is the point of a private page (user, #69).
2. Move the 2 pages there. Public links to them become plain text
   "(private wiki: NAME)" so the link check stays clean.
3. Update rules: project CLAUDE.md ("Track every server change"),
   README, show-session-facts.sh, vps-builder files point to the
   private path. Decision record (new number).
4. Private copy in the web app: render-private-wiki merges public +
   private pages (private ones listed under "Private" on the index).
5. Tests: merged render shows both; public wiki has no file or link
   to a moved page; private-data scan still clean.

## Not done (user's call)
Old versions of the moved pages stay in the public repo's history
(and its Pages builds). Removing them means rewriting the public
history (force push): hard to undo, breaks existing links. My view:
not needed now (the scan found no IPs, secrets or names), but ask.

## Phases (each one worker card, in build order; "built: #N" marks a built step)

1. Private folder pushed by `save-personal-configs.py` (built: #69).
2. The two pages moved, public links turned into plain text (built: #69).
3. Rules, README, session facts and vps-builder files point to the private path; decision 0032 (built: #69).
4. Private copy in the web app: `render-private-wiki` merges public and private pages (built: #69).
5. Tests: merged render shows both, public wiki has no moved page or link, private-data scan clean (built: #69).

Nothing is left to build. Not in the list: rewriting the public history, which is the user's call (#69).
