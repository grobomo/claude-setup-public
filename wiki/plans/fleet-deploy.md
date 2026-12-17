# Plan: deploy to many VPSes safely (#68)

Status: building: step c (move the admin key into the fleet secret; needs the user's yes), step e (howto page; decision 0037 exists) left. Steps a, b, d built (#68). Draft 2026-12-09 CST. Practice target: VPS2. User ask
(#68): "most secure while relatively convenient; imagine 100
VPSes; practice on this one and document it."

## Problem today
Claude's account here holds the VPS2 `deploy` key, and `deploy`
has passwordless sudo. Anything that takes over Claude's account
(or root here) owns every VPS too, and can erase their logs.

## Design (one rule per point)
1. No admin key on the Claude server. The fleet admin key lives
   only in a GitHub Actions environment secret ("fleet").
2. Changes run from a workflow, never from a laptop or this
   server. The "fleet" environment needs the user's approval
   (a tap on the phone) before a job can read the key.
   Source (checked 2026-12-09): GitHub docs,
   https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments
   - a job cannot read environment secrets until a required
     reviewer approves; unapproved jobs fail after 30 days.
   - LIMIT: on Free/Pro/Team plans required reviewers work
     only in PUBLIC repos. So the workflow lives in the public
     repo; inventory (hostnames/IPs) and known_hosts go in
     environment secrets too, never in the repo (rule 8).
   - Admins can bypass by default: turn that off for "fleet".
   - "Prevent self-review" stays off (the user both starts
     and approves; Claude cannot approve: no admin token).
3. Claude writes the playbooks (Ansible roles in this repo),
   tests them in CI containers, opens the change; the user
   approves the deploy job. Same as gsu: Claude plans, the user
   says yes, a fixed tool runs it.
4. Claude gets a read-only login per VPS (`claude-ro`: no sudo,
   member of systemd-journal/adm) for checks and tests.
5. Logs: each VPS sends rsyslog over TLS with a client cert to
   the log host. Receiving needs no shell account at all
   (mutual TLS on 6514). Private keys are made on each host and
   never leave it; only CSRs move.
6. Host keys pinned: known_hosts lives in the repo; a changed
   host key fails the job.
7. Rollout: canary 1 host, checks, then batches (Ansible
   `serial: [1, "10%", "100%"]`, `max_fail_percentage: 0`).
8. Every run leaves a record: the workflow log + a git commit.

## Steps on VPS2 (each tested, break test where possible)
a. Role `vps_claude_ro_user` (modules/vps-builder) (read-only account, key from repo).
b. Workflow `deploy-fleet` with environment "fleet",
   inventory with VPS2 only, pinned host key.
c. Move the key: new admin keypair; public half added to
   VPS2 by the workflow-run old key; private half to the
   GitHub secret via `gh secret set` from stdin; local copy
   shredded; old key removed from VPS2. Check: Claude's ssh
   as deploy fails, as claude-ro works.
d. Role `log_receiver` / `log_sender` (rsyslog TLS) as in
   [log-forwarding](log-forwarding.md); break test: wrong CA is refused.
e. Docs: wiki/howto/deploy-to-many-vpses.md + decision record.

## Needs the user's yes (security boundary)
- Step c puts a secret (admin key) in GitHub and takes my
  admin access away. Residual: the key exists on this server
  for a moment while it is made.

## Prior art and community (rule 7, 2026-12-09)
- Web: the common pattern is key in a secret, written to a
  0600 file in the job, `needs:` staging -> production with
  required reviewers on production. Blogs, not official:
  https://oneuptime.com/blog/post/2026-02-21-how-to-run-ansible-playbooks-in-github-actions/view
  https://www.env0.com/blog/running-ansible-playbooks-in-ci-cd-github-actions-gitlab
  Some set ANSIBLE_HOST_KEY_CHECKING=false: we do NOT
  (pinned known_hosts, point 6).
- Reddit (quarantined summary, community opinion): r/ansible
  and r/selfhosted had nothing on GH Actions approval gates;
  general advice: keep keys off disk, `no_log: true` on tasks
  that touch secrets. Adopt no_log in the roles.
- No existing project found that does the whole thing; build
  from plain Ansible + one workflow (nothing new to vet
  except ansible-core from the distro/pip, rule 6 at step b).

## Phases

Step c (move the admin key into the fleet secret) is left out: it needs the user's yes. Letters are the steps above.

1. Step a, role vps_claude_ro_user (built: #68)
2. Step b, workflow deploy-fleet with environment "fleet" (built: #68)
3. Step d, log_receiver / log_sender roles (built: #68)
4. Step e, wiki/howto/deploy-to-many-vpses.md (decision 0037 exists)
