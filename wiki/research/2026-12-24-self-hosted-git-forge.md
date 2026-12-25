# Self-hosted Git forge instead of hosted GitHub (#2845)
<!-- Index: Self-hosted Git forge instead of GitHub (#2845) || Forgejo, Gitea, GitLab CE, GHES; GitHub use count; mirror vs move -->

Checked 2026-12-24. Part of #1728. Question: should we run our own Git forge instead of (or next to) hosted GitHub? Nothing was installed; this is desk research. Many sources are blogs and some are vendor pages, so each claim says where it came from. Where I could not confirm a fact, it says so.

## Summary

- Short list: **Forgejo** is the only candidate that is light, fully free software, and has an Actions-style CI. GitLab CE is far heavier. Gitea is close to Forgejo but company-led. GitHub Enterprise Server (GHES) is paid, a VM appliance, and not a fit for a small host.
- Our GitHub use is deep: about 115 scripts call `gh` (non-test), 16 workflows, and GraphQL for the project board. A full move is a project of its own, not a swap.
- The heartbeat (`github-beat`) is worth keeping on an outside service: a forge on the same server cannot tell us the server is down.
- Recommendation: do not move now. If we do anything, run a **Forgejo mirror as a backup** (low cost, no change to tools) and revisit a move only if GitHub becomes a problem. Details at the end.

## The four candidates

- **License**
  - Forgejo: GPL-3.0-or-later, moved from MIT in Aug 2024 ([Wikipedia](https://en.wikipedia.org/wiki/Forgejo))
  - Gitea: MIT, but open core: part of the cloud code is not free ([Forgejo comparison](https://forgejo.org/compare-to-gitea/))
  - GitLab CE: CE is free; official servers run a source-available EE ([Forgejo comparison](https://forgejo.org/compare/))
  - GHES: Proprietary, not free software ([Forgejo comparison](https://forgejo.org/compare/))
- **Cost**
  - Forgejo: Free
  - Gitea: Free (paid Enterprise and Cloud exist)
  - GitLab CE: Free (CE)
  - GHES: Per-user license; I found no current price. Only the 2011 launch price (5000 USD per 20 users per year) turned up ([GitHub blog](https://github.blog/2011-11-01-introducing-github-enterprise/)); ask GitHub sales
- **Memory**
  - Forgejo: About 120 MB idle, 350 MB loaded, 512 MB advised ([selfhosting.sh](https://dev.to/selfhostingsh/forgejo-vs-gitlab-ce-8a1), a blog)
  - Gitea: no number found, so no claim
  - GitLab CE: Docs: 16 GB / 8 vCPU single node, 8 GB if memory-constrained ([GitLab docs](https://docs.gitlab.com/install/requirements)); blog says 3.5-4 GB idle ([selfhosting.sh](https://dev.to/selfhostingsh/forgejo-vs-gitlab-ce-8a1))
  - GHES: x86-64 VM only, 200 GB root disk default, at least 6.5 GB memory per vCPU on cloud ([GHES docs](https://docs.github.com/en/enterprise-server@3.20/admin/monitoring-and-managing-your-instance/updating-the-virtual-machine-and-physical-resources/increasing-cpu-or-memory-resources), [VMware guide](https://docs.github.com/en/enterprise-server@3.22/admin/installing-your-enterprise-server/setting-up-a-github-enterprise-server-instance/installing-github-enterprise-server-on-vmware))
- **Maintainer**
  - Forgejo: Codeberg e.V., a non-profit; fork of Gitea since Dec 2022 ([Wikipedia](https://en.wikipedia.org/wiki/Forgejo))
  - Gitea: For-profit company owns the trademark and domain; copyright assignment for contributors ([Forgejo comparison](https://forgejo.org/compare-to-gitea/), a rival's view)
  - GitLab CE: GitLab Inc. ([Wikipedia](https://en.wikipedia.org/wiki/GitLab))
  - GHES: GitHub, a Microsoft subsidiary ([Wikipedia](https://en.wikipedia.org/wiki/GitHub))
- **Current version seen**
  - Forgejo: 16.0.4, 10 Sep 2026; 15 is the LTS line ([Wikipedia](https://en.wikipedia.org/wiki/Forgejo))
  - Gitea: Not checked
  - GitLab CE: Not checked
  - GHES: 3.22 docs exist

### Advisories and track record

- Forgejo had a critical RCE through a crafted template repository (CVE-2026-89094), fixed in 16.0.4 and 15.0.8 ([Debian tracker](https://security-tracker.debian.org/tracker/CVE-2026-89094), [LWN](https://lwn.net/Articles/1093671/)). A securityonline report gives different affected versions than Debian; check the upstream advisory before relying on the range. Also an Org-mode file-read bug (CVE-2026-59774) shared with Gitea, fixed in 15.0.6 and 16.0.2 ([oss-security](https://openwall.com/lists/oss-security/2026/08/10/3)).
- Forgejo says it publishes advance notice of security releases to everyone; it says Gitea gives it "for customers only" ([Forgejo comparison](https://forgejo.org/compare-to-gitea/), partisan source).
- Meaning for us: any forge is an internet-facing app we must patch fast. Distro packages exist (Fedora 43 has a forgejo security update, per [Tenable](https://www.tenable.com/plugins/nessus/291277)), but I could not confirm an EL10 package or how fast it follows upstream; check that before relying on it.
- I did not research GitLab or Gitea advisory counts. I make no claim about how often either ships security releases.
- Forgejo has no RPM on its own install page: binary, Docker, or third-party packaging ([Forgejo install](https://forgejo.org/docs/latest/admin/installation/)). Our server rules prefer signed dnf packages, so this needs a decision.

## API fit

- **Issues, PRs, labels**
  - Forgejo / Gitea: Yes. Built-in GitHub importer copies issues, PRs, labels, milestones, comments ([Gitea docs mirror](https://www.mintlify.com/go-gitea/gitea/integrations/migrations))
  - GitLab CE: Yes (merge requests, not PRs)
  - GHES: Same as GitHub
- **Project board**
  - Forgejo / Gitea: Not at GitHub's level: the Forgejo comparison rates project management "Not yet" for Forgejo and Gitea ([Forgejo comparison](https://forgejo.org/compare/)). No GraphQL
  - GitLab CE: Yes
  - GHES: Yes (GraphQL)
- **Actions-style CI**
  - Forgejo / Gitea: Forgejo Actions: "familiarity, not compatibility"; `permissions` and `continue-on-error` job keys ignored; runner image differs ([Forgejo docs](https://forgejo.org/docs/latest/user/actions/github-actions/)). Forgejo's own comparison rates "advanced CI" "Not yet"
  - GitLab CE: GitLab CI, a different YAML format; a rewrite
  - GHES: Actions, same as GitHub; needs external blob storage and 25% more CPU and memory ([VMware guide](https://docs.github.com/en/enterprise-server@3.18/admin/installing-your-enterprise-server/setting-up-a-github-enterprise-server-instance/installing-github-enterprise-server-on-vmware))
- **gh-style CLI**
  - Forgejo / Gitea: `fj` (forgejo-cli) opens, edits, comments on issues and PRs and merges PRs ([README](https://docs.rs/crate/forgejo-cli/0.5.0/source/README.md)); `tea` for Gitea, but a 2026 write-up says it lacks CI, secrets and milestones commands ([nesbitt.io](https://nesbitt.io/2026/03/13/forge.html)); an FFmpeg thread found the Forgejo CLI far behind `glab` ([ffmpeg-devel](https://ffmpeg.org/pipermail/ffmpeg-devel/2025-January/338921.html))
  - GitLab CE: `glab`
  - GHES: `gh` works as is
- **Own REST API**
  - Forgejo / Gitea: Gitea-style `/api/v1`, not GitHub-shaped
  - GitLab CE: Own REST and GraphQL
  - GHES: GitHub-shaped

Net: GHES keeps every tool working but costs money and a VM. The free forges need every `gh` and `api.github.com` call rewritten.

## Our GitHub uses (counted 2026-12-24 on main)

Counted with grep over `tools/` and `modules/` (counts include some multi-use lines; treat as order of magnitude).

- **`gh pr` calls**
  - Count: 108
  - What a forge would need: PR list, view, create, merge, checks, update-branch. Forgejo: `fj` or API. Merge gates (`self-merge-pr`, `guard-protected-merge.py`) read check status
- **`gh api` calls**
  - Count: 82
  - What a forge would need: Rewrite to the forge's `/api/v1`. Paths seen: issues and comments, pulls (merge, files, comments), `commits/*/check-runs`, `compare`, `actions/runs`, repo contents, `user`
- **`gh issue` calls**
  - Count: 46
  - What a forge would need: Issue list, comment, edit, labels; the cards live in a private board repo
- **`gh run` calls**
  - Count: 20
  - What a forge would need: Workflow run list and logs: forge CI API
- **`gh auth` / `gh repo` / `gh label`**
  - Count: 12 / 7 / 7
  - What a forge would need: Token handling, repo info, label sync
- **GraphQL and project board**
  - Count: 7 files (`tools/board`, `route-start`, `set-issue-priority`, `report-card-flow`, `check-manager-repo-project`, `gh-limit-check`, daily-reflection collector)
  - What a forge would need: The biggest gap: the project board and its fields have no equal on Forgejo
- **`api.github.com` direct**
  - Count: 7 files (`create-pod-beat-comments`, deadman `channels.py`, `github-beat`, `check-beat-comments.py`, tests)
  - What a forge would need: The heartbeat, see below
- **Files that use `gh` at all**
  - Count: about 115 (non-test)
  - What a forge would need: Hottest: `route-start`, `update-pr-branch-if-stale`, `guard-protected-merge.py`, `steps-to-pending`, `secretary`, `route-prs`, `board`
- **Hooks tied to the `gh` name**
  - Count: `deny-raw-gh-comment.py`, `deny-pipeline-actions.py`
  - What a forge would need: Re-point the deny rules to the new CLI
- **Workflows**
  - Count: 16 files, 48 jobs (47 `ubuntu-latest`, 1 `ubuntu-24.04`)
  - What a forge would need: Few third-party actions (`upload-artifact`, `deploy-pages`, one reusable workflow). Pages publishing (`publish-wiki-pages`) has no Forgejo twin on our host. We would also own runner capacity and CI images (`mirror-ci-images.yml`)

Two ties matter most:

1. **The heartbeat.** `github-beat` and the deadman check write and read GitHub issue comments so that something outside the server notices when it goes quiet. A forge on the same host cannot do that job. A move would need a second outside service, which defeats the point.
2. **Workers' tokens.** Worker tokens are scoped for GitHub (for example no `workflow` scope, worker-notes). Every scope and guard would be redone.

## Mirror first or full move

- **Change to our tools**
  - Mirror (keep GitHub, forge is a copy): None
  - Full move: About 115 scripts, 16 workflows, board
- **What it buys**
  - Mirror (keep GitHub, forge is a copy): Backup of code and, with the importer, issues and PRs, if GitHub locks or loses the repo
  - Full move: Independence from GitHub limits, outages, rate limits
- **Cost**
  - Mirror (keep GitHub, forge is a copy): One small service (Forgejo is about 0.5 GB)
  - Full move: A project of many cards; CI re-tuning; loss of GitHub-only features
- **Risk**
  - Mirror (keep GitHub, forge is a copy): Push mirrors force-push and overwrite the remote; mirrors can fail quietly when a token expires ([Forgejo mirrors](https://forgejo.org/docs/latest/user/repo-mirror/), [homelab write-up](https://homelab-docs-cwy.pages.dev/plans/forgejo-github-mirror-2026-03-02))
  - Full move: Issue migration is slow under GitHub rate limits and some comments were missed in earlier attempts; subscribers get no notice ([Gitea forum](https://forum.gitea.com/t/migrating-from-gitlab-to-gitea-best-practices-and-challenges/10290), [ProseMirror](https://discuss.prosemirror.net/t/prosemirrors-migration-to-forgejo/8974))

Note: the Forgejo mirror docs I read cover push mirrors in detail. Pull mirrors (forge pulls from GitHub) exist in the same page, but I did not confirm every option; read it before building.

## Community opinion (labelled; weak evidence)

**Community opinion (Reddit, not docs).** Commenters in r/selfhosted; one opinion each, weak evidence. Stack Exchange: a search found no relevant question.

- Gitea users report no problems with Gitea ([Reddit: Gitea vs Forgejo, end of 2026](https://reddit.com/r/selfhosted/comments/1y9acg1/gitea_vs_forgejo_at_end_of_2026/), [Reddit: differences between Gitea and Forgejo](https://reddit.com/r/selfhosted/comments/1rlrgbw/how_are_the_differences_between_gitea_and_forgejo/)).
- Forgejo is preferred over Gitea for its governance ([Reddit: Gitea vs Forgejo, end of 2026](https://reddit.com/r/selfhosted/comments/1y9acg1/gitea_vs_forgejo_at_end_of_2026/), [Reddit: differences between Gitea and Forgejo](https://reddit.com/r/selfhosted/comments/1rlrgbw/how_are_the_differences_between_gitea_and_forgejo/)).
- One user has run Forgejo for over a year and is happy ([Reddit: Gitea vs Forgejo, end of 2026](https://reddit.com/r/selfhosted/comments/1y9acg1/gitea_vs_forgejo_at_end_of_2026/), [Reddit: differences between Gitea and Forgejo](https://reddit.com/r/selfhosted/comments/1rlrgbw/how_are_the_differences_between_gitea_and_forgejo/)).
- Migration between Gitea and Forgejo looked easy both ways ([Reddit: Gitea vs Forgejo, end of 2026](https://reddit.com/r/selfhosted/comments/1y9acg1/gitea_vs_forgejo_at_end_of_2026/), [Reddit: differences between Gitea and Forgejo](https://reddit.com/r/selfhosted/comments/1rlrgbw/how_are_the_differences_between_gitea_and_forgejo/)).
- One user saw Forgejo errors on a Raspberry Pi where Gitea worked ([Reddit: Gitea vs Forgejo, end of 2026](https://reddit.com/r/selfhosted/comments/1y9acg1/gitea_vs_forgejo_at_end_of_2026/), [Reddit: differences between Gitea and Forgejo](https://reddit.com/r/selfhosted/comments/1rlrgbw/how_are_the_differences_between_gitea_and_forgejo/)).
- Gitea and Forgejo Actions are near drop-in for GitHub Actions ([Reddit: Gitea vs Forgejo, end of 2026](https://reddit.com/r/selfhosted/comments/1y9acg1/gitea_vs_forgejo_at_end_of_2026/), [Reddit: differences between Gitea and Forgejo](https://reddit.com/r/selfhosted/comments/1rlrgbw/how_are_the_differences_between_gitea_and_forgejo/)).
- The GitLab prompt-injection thread (173 points) split commenters ([Reddit: GitLab prompt injection](https://reddit.com/r/selfhosted/comments/1yhp74t/gitlab_pushes_a_prompt_injection_to_every_instance/)).

- Blog, 2026: "easiest self-hosted git server yet" after a home-lab test ([virtualizationhowto](https://www.virtualizationhowto.com/2026/09/i-tried-forgejo-in-my-home-lab-it-might-be-the-easiest-self-hosted-git-server-yet/)). Home-lab bias.
- Blog: moving by hand, repo by repo, using the "Migrate from GitHub" form and a token ([dev.to](https://dev.to/exler/migrating-from-github-to-a-self-hosted-forgejo-instance-3gn8)).
- Write-up: CI workflows, metadata, OAuth callbacks and webhooks took the most effort in a large migration ([sesamedisk](https://sesamedisk.com/moving-off-github-gitlab-forgejo/)). Third-party blog, not checked.
- Tildes and Lemmy homelab posters call Forgejo or Gitea far lighter than GitLab ([Tildes](https://tildes.net/~comp/1icq/forgejo_is_now_copyleft_just_like_git)). Fedora is moving towards Forgejo ([Tildes](https://tildes.net/~comp/1kj6/fedora_moves_towards_forgejo)).
- Several of the "2026 comparison" blogs are affiliate or hosting-vendor content ([tech-insider](https://tech-insider.org/gitea-vs-forgejo-vs-gitlab-2026/)); I used them only for rough RAM and licence points, and the official pages for the rest.

## Recommendation

1. **Do not do a full move.** The cost is about 115 scripts, the board, and 16 workflows, and the gain is not a present problem. The project board and CI are the weakest points on every free forge, by the forge's own comparison.
2. **Keep GitHub for the heartbeat in any case.**
3. **If we want insurance, add a Forgejo as a backup mirror.** Pick Forgejo over Gitea (non-profit, GPL, public advisories) and over GitLab CE (8 to 16 GB). Run it on a separate small host, not the server it protects. It needs a user decision: a new service, a token, and a packaging choice (no RPM from upstream).
4. Open follow-up cards only if the user wants it: (a) a mirror plan, (b) a prototype that points `tools/board` at the Forgejo API, to measure the real gap before any move.

Not done: nothing installed; GHES price and Gitea/GitLab advisory counts not found.
