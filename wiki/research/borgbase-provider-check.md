# BorgBase: who runs it, and risks to its operation

Checked 2026-12-08 for claude-comms#11 (backup provider choice).

## Facts (from BorgBase's own pages)
- Operator: "BorgBase, operated by Peakford Ltd" (borgbase.com/tos).
  No registration number or address on the site (/about, /imprint,
  /terms: 404).
- Law: "governed by the laws of Malta" (tos s.21); regulator named:
  Malta's Information and Data Protection Commissioner (borgbase.com/gdpr s.10).
- Data: account data in the EU; backups in the region you pick (EU
  or US). Subprocessors: Hetzner Online GmbH (EU), EndOffice, LLC
  (US), netcup GmbH (borgbase.com/gdpr s.6). Billing data in Germany
  (borgbase.com/privacy s.6).
- Shutdown: "a minimum of 180 days' notice" (tos s.18).
- No uptime guarantee (tos s.8); "no additional geographic
  redundancy ... no backup of your backup" (tos s.14).

## Not found
- No legal problems, lawsuits or breaches in web searches.
- "Peakford Ltd" not found in a web search; the Malta Business
  Registry (paid lookup) would confirm it. Not checked.
- Company size, age, funding: not stated anywhere.

## Community (Reddit, opinion, not docs)
- 2023-08: one US storage server offline for several days during a disk
  expansion, not announced; status page promised compensation
  (r/BorgBackup 15o31jp, firsthand).
- 2023-09: short website outage; backups kept working (r/BorgBackup
  16kaogx, firsthand; the operator replied in the thread).
- 2020: "Borgbase wins hands-down on service" vs rsync.net
  (r/BorgBackup k0z4al, firsthand).
- The operator posts on Reddit and maintains Vorta (Borg desktop
  GUI, github.com/borgbase/vorta): a small, founder-run business.

## Risk summary
Small company (one-founder feel), Malta law, EU hosting via Hetzner.
Main risks: a small company can stop (180 days' notice softens it),
and single-copy storage. Both are covered by keeping a SECOND backup
copy elsewhere (3-2-1 rule) and by encrypting client-side (Borg and
restic both do), so the provider never sees the data.
