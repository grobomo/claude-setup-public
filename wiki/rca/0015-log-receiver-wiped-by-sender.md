# 0015: VPS2 stopped receiving logs after step 4
<!-- Index: RCA 0015: VPS2 stopped receiving logs after step 4 || (#68) -->

Found: 2026-12-12 15:20 CST, by me, checking step 4 by hand
before answering "what is next?" on #68. Fleet deploy
48985502799 had passed (ok=133, failed=0).

## Symptom
On VPS2: nothing listened on port 6514, no /var/log/remote,
and rsyslog said "cannot connect to ...:6514: Connection
refused" every 10-20 s. VPS2 is both receiver and sender.

## Cause chain (5 whys)
1. Why no listener? /etc/rsyslog.d had the sender files only.
2. Why? site.yml runs the receiver play, then the sender play.
   Each calls the rhel-system-roles logging role with
   `logging_purge_confs: true`.
3. Why does that matter? Purge removes "config files generated
   by the previous logging role run" (role README, line 488,
   /usr/share/ansible/collections/ansible_collections/redhat/
   rhel_system_roles/roles/logging/README.md). So the second
   call wiped the first.
4. Why not seen while writing? Each role was written for a
   host with one job. A host with both jobs was added in step 4
   (smoke test), without re-checking the roles.
5. Why did "passed" ship it? The deploy only proves Ansible
   ran. Nothing checked that a log line arrived.

## Why tests missed it
- test_log_role_vars.sh ran each role on its own.
- The e2e job uses separate containers (log1 receives, web1
  sends); no container had both jobs.

## Fix
- vps_log_receiver keeps its parts (input, output, flow) as
  facts. It calls the logging role only if the host is not
  also in log_senders. vps_log_sender merges those facts into
  its single call.
- New test 3 in test_log_role_vars.sh: one host in both
  groups; the last logging call must contain the remote input.
  It failed before the fix ("basics,remote" then "basics") and
  passes after (one call: "basics,remote").

## Prevention
After a deploy, check the result, not the exit code: here,
`logger` a line on the sender, find it on the receiver.
