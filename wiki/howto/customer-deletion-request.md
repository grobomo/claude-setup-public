# How to handle a customer deletion request (#3746)
<!-- Index: Customer deletion request || delete one customer's records, and check each kept item (part of #1199) -->

When a customer asks us to delete their data, work through every item the terms page lists under "What we keep" ([terms and risks](../legal/terms-and-risks.md)). Each item has a Check (how to see it is gone) and an Undo (what to do if it was removed by mistake). Use the customer's setup issue as REF, in the full form OWNER/setup-CUSTOMER#N (#4542): the acceptance tools refuse a bare #N, so another customer's issue 1 is never touched.

## Items we keep

- **Setup issue**
  - Check: the customer's own private setup repo is deleted (`gh repo delete OWNER/setup-CUSTOMER`) or, if kept, the issue is closed with its body and comments removed and the customer's collaborator invite removed; the repo's Collaborators list no longer shows them.
  - Undo: not possible once deleted; make a new private repo, invite the customer again and open a new setup issue. A removed collaborator can be invited again.
- **Setup issue list**
  - Check: the customer's line (`OWNER/setup-CUSTOMER#N CARD`) is gone from the planner's private list file `~/.config/claude-setup/customer-setup-issues.txt` (`grep -F 'OWNER/setup-CUSTOMER#N' ~/.config/claude-setup/customer-setup-issues.txt` prints nothing). Run `tools/forget-customer-records --issue REF --issue-list ~/.config/claude-setup/customer-setup-issues.txt --dry-run` first to see the count, then without `--dry-run`; run it again: it must print `removed 0 lines`. It drops each line whose first field is exactly REF, keeps the rest byte for byte and keeps mode 0600; it refuses (exit 2) a missing, symlinked, in-repo or group- or world-writable file.
  - Undo: add the line again when the customer's setup issue is open again.
- **Acceptance record**
  - Check: run `tools/forget-customer-records --issue REF --log TERMS_LOG --log CONSENT_LOG --dry-run` first to see the counts, then without `--dry-run`; run it again: it must print `removed 0 lines` for each log.
  - Undo: record the acceptance again with `tools/record-terms-acceptance` and `tools/record-consent-acceptance`, only if the customer accepts again.
- **Action log**
  - Check: run `tools/forget-customer-records --find REF --in DIR` (DIR is the private action log place; also run it with the customer's page URLs as TEXT); it must print `found 0 files`. Any listed file is edited by hand, then run it again. Lines older than retention_days are already gone.
  - Undo: not possible; the log is not restored. Tell the customer.
- **Page-text files**
  - Check: run `tools/forget-customer-records --find REF --in DIR` (DIR is the private place for the page-text files); it must print `found 0 files`; a listed file is removed by hand, then run it again.
  - Undo: not possible; page-text files are not restored.
- **Console session dirs**
  - Check: run `tools/forget-customer-records --sessions DIR --server-id ID --dry-run` (DIR holds the `session.*` dirs; ID is the customer's server id) to see the count, then without `--dry-run`; run it again: it must print `removed 0 session dirs`. It removes each `session.*` dir whose `actions.jsonl` has an action starting `target ID `.
  - Undo: not possible; session dirs are not restored.
- **Server IPs**
  - Check: run `tools/forget-customer-records --find ADDRESS --in DIR` (DIR is the private place; once per address); it must print `found 0 files`; a listed file is edited by hand, then run it again.
  - Undo: ask the customer to send the addresses again.

## Notes
- The tool edits the setup issue list and the two acceptance logs, and removes the console session dirs; the other items are removed by hand and checked as above.
- Logs and DIR must be outside the repo and not symlinks; the tool refuses (exit 2) otherwise and changes nothing.
- `--find` also reads inside `.gz` and `.tar.gz` files (found by their first bytes, up to `FIND_GZIP_MAX` bytes, default 256 MiB); a listed archive is removed by hand. A file shown as `(cannot check: WHY)` could not be read in full and counts as found: fix the cause or check it by hand, then run again (#4749).
