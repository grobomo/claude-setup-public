# Lesson: write a post so the claim gate can check it: opinions labelled, facts quoted, each with evidence it can open (#1728)
Topics: board-and-github wiki-and-docs
<!-- Index: Lesson: write a post so the claim gate can check it (#1728) -->

While I posted the #1728 walkthrough, `tools/secretary say` refused several drafts. The claim gate (`tools/check-claims`) wants every number and every cause to come with evidence it can load itself.

What passed:
- A heading that is my opinion says so: "RC6, I think: no sense of time."
- A fact is a verbatim quote with its place ("RCA 0029, lines 41-42: ...") followed by "(evidence N)".
- The Evidence: list uses kinds the gate can load: OWNER/REPO#N, a commit sha, a path in the repo or the state dir (optionally path:line), or an https URL on its allowlist (`tools/check-claims` line 60). Command output becomes a citable path with `tools/keep-output CMD ...`.

What failed: bare causal sentences ("X caused Y"), and a URL into a private repo. The gate fetches URLs without a login and refuses redirects (`fetch_url` in `tools/check-claims`), so it can never load a private page.

Check: before `say`, every number and every "because" in the draft has "(evidence N)" or reads as "I think".
