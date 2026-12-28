# How to handle a customer deletion request (#3746)
<!-- Index: Customer deletion request || delete one customer's records, and check each kept item (part of #1199) -->

When a customer asks us to delete their data, work through every item the terms page lists under "What we keep" ([terms and risks](../legal/terms-and-risks.md)). Each item has a Check (how to see it is gone) and an Undo (what to do if it was removed by mistake). Use the customer's setup issue number as REF.

## Items we keep

- **Setup issue**
  - Check: the private setup issue is closed and its body and comments are removed on the private board; searching the board for REF finds nothing of the customer's.
  - Undo: not possible once deleted; ask the customer to open a new setup issue.
- **Acceptance record**
  - Check: run `tools/forget-customer-records --issue REF --log TERMS_LOG --log CONSENT_LOG --dry-run` first to see the counts, then without `--dry-run`; run it again: it must print `removed 0 lines` for each log.
  - Undo: record the acceptance again with `tools/record-terms-acceptance` and `tools/record-consent-acceptance`, only if the customer accepts again.
- **Action log**
  - Check: grep the private action log place for the customer's page URLs and issue REF; nothing is found. Lines older than retention_days are already gone.
  - Undo: not possible; the log is not restored. Tell the customer.
- **Masked screenshots**
  - Check: list the private screenshot place for files of that issue; none are left.
  - Undo: not possible; screenshots are not restored.
- **Console session dirs**
  - Check: run `tools/forget-customer-records --sessions DIR --server-id ID --dry-run` (DIR holds the `session.*` dirs; ID is the customer's server id) to see the count, then without `--dry-run`; run it again: it must print `removed 0 session dirs`. It removes each `session.*` dir whose `actions.jsonl` has an action starting `target ID `.
  - Undo: not possible; session dirs are not restored.
- **Server IPs**
  - Check: grep the private place for the customer's server addresses; none are left.
  - Undo: ask the customer to send the addresses again.

## Notes
- The tool edits the two acceptance logs and removes the console session dirs; the other items are removed by hand and checked as above.
- Logs and DIR must be outside the repo and not symlinks; the tool refuses (exit 2) otherwise and changes nothing.
