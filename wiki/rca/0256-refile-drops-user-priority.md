# RCA: a refiled user ask lost its user priority (#5247)
<!-- Index: RCA: refile drops user priority || fixed in #5247, part of #1728 -->

Found: 2027-01-01, delegate dl-ecab9ec7. Part of #1728.

## Symptom
The manager refiled two user keys (dl-b6a69d7e, dl-dba03fa4, both "priority": "user") as dl-95b1112c and dl-e1ab435a without --priority user. Their cards (#4926, #4922) got only by-claude and process at prio 3 and sat Queued about 5.5 h; #4926 had a user deadline of 2027-01-02 18:00. The SESSION FACTS line "user keys pending over 10 min: 0" stayed 0.

## 5 whys
1. Why did no worker take the cards? They had no P1 and no p0-of-1728, so the router ranked them as ordinary work behind the P0.
2. Why no P1? The filer gives user labels by the key's own "priority" row; the refile row had none.
3. Why none? tools/delegate took the priority only from the --priority flag; a text that says "refiles dl-X" was just text.
4. Why did no signal see it? The summary counted user keys pending without a card; both keys had cards. Nothing compared a carded user key with its labels, and a refile was not linked to the key it replaced.
5. Why was it a manual step? The link "this replaces that" lived only in free text, with no reader in code (lesson 937: one rule, one function).

## Fix
One rule in tools/delegate_ledger.py (`inherited_user`): a text that refiles, supersedes or replaces a user key is itself a user key. tools/delegate sets "priority": "user" on such a row (and says so on stderr); the ledger treats an old row the same way, so the filer, the #5002 sweep and p0_step (band 0) label it P1 and p0-of-N. `delegate-ledger --summary` adds "USER CARDS WITHOUT P1: #N ..." for an open user-key card lacking P1.

## System that prevents it
Enforced by: tests/test_delegate_refile_user.sh
Proof signal: "USER CARDS WITHOUT P1" absent from the SESSION FACTS delegate ledger line, 24 h after merge
Check: bash tests/test_delegate_refile_user.sh

tests/test_delegate_refile_user.sh: a fake ledger with user key X and a "refiles X" text gets priority user, band 0, the sweep labels its card, and the summary flags a card without P1. Removing the inheritance fails it.
