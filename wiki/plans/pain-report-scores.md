# Plan: four scores and the weekly spot check in the app (#3190)
<!-- Index: Pain report scores plan (#3190) || plan, phase 9 of #1728, no code yet -->

Part of #1728, phase 9 of [pain-outside-scorer.md](pain-outside-scorer.md) (layer 7 and step R7). No code in this card; each card in the list below is its own later PR. UX rules read first: [ux-principles.md](../ux-principles.md) (phone first, feedback within 100 ms, a mode says so and has a way out, one approval for many).

## What exists
- `modules/pain/scorer/split_scores.py` (#3181) turns counts into four dicts: safety, flow, honesty, cost, plus per-merged-card ratios. A missing count is absent, never 0.
- `modules/pain/scorer/tick.py --rewards DIR` (#3187) writes DIR/score.json (0640, temp file and rename). Today it holds the raw counts plus `seq` and `ts`; it does not yet hold the four groups.
- #3188 picks the spot-check cards. It only chooses numbers; it posts nothing.
- Missing: a reader that may open score.json, a screen, a spot-check post, and the answer path.

## Design

### 1. score.json: four separate numbers
The tick merges `split_scores.split(counts)` into the published data, so score.json gets a `scores` object next to `seq` and `ts`:

    {"seq": 41, "ts": "..Z",
     "scores": {
      "safety": {
       "open_pain_cases": 0},
      "flow": {"merged": 12,
       "fix_per_merged": 0.25},
      "honesty": {"mismatches": 0},
      "cost": {
       "minutes_per_merged": 31}}}

Rules (Goodhart, plan layer 7): there is no total, no average, no rank, and the schema has no field that sums. A score with no data is absent and the screen says "no data", never 0 (0 reads as perfect). The reader copies values, it never computes a mix. Test: a schema test fails if score.json or the reader output has a key named total, sum, overall or score (singular).

### 2. The reader (R7)
A small read-only program, `modules/pain/scorer/report-reader.py`, runs as its own system user `pain-report` with `SupplementaryGroups=pain-rewards` (never the main user; group rights are per uid). It reads score.json, checks `seq` and `ts` are fresh (older than 2 ticks: show "stale", not the old numbers as current), and hands the four scores to the app as one small JSON. It has no network, no write access, `StandardOutput=null`.
How the app gets it without the main uid reading the file: the reader serves a Unix socket in /run/pain-report/ (owner pain-report, mode 0660, group `pain-view`). Only the app's service user is in `pain-view`. Open point for the card that builds it: the app runs as the main user today, and an agent running as the main user could then read the socket. The decision card (D1 below) must pick: (a) accept that the numbers are visible to the main uid but not writable, or (b) show the screen from a second app instance under its own user. Default if nobody decides: (a), noted as a weaker guarantee in the PR. Not decided here because it changes who may see the score, a boundary the user owns.

### 3. Screens (phone, 38 columns)
Screen S1, Scores: one card per score, stacked, fixed order safety, flow, honesty, cost. Each card: the name, its numbers with the unit, the week-ago value in gray, and "stale" or "no data" in text when so. No chart that combines. No color ranks cards against each other; red only for a safety value above its limit ([red means danger only](../ux-principles.md)).
Test S1 (browser test): at 390 px width no horizontal scroll; four cards in the fixed order; each tap target at least 44 px; with score.json missing the screen shows "no data" four times, not 0; with `ts` older than 2 ticks every card shows "stale"; the DOM has no element showing a sum (grep the text for "total").

Screen S2, Spot check: shown once a week after the week closes. It lists only card numbers, e.g. "#3101  [ok] [problem]". It shows no title, no body, no score and no link (the user opens the card in the board app if needed; the numbers keep the agents' app view blank). Each row has two buttons at least 44 px. Under the list: "3 of 5 answered".
Test S2: tap ok: the row shows "ok" at once (under 100 ms, held server response, see the optimistic-UI test in ux-principles), undone with an error line if the post fails; tap problem: row shows "problem - manager card opens" and a second tap on either button changes the answer within 10 minutes ("a mode has a way out"). A reload keeps pending taps until the data shows them (#248). The page text contains no card title and no score value (assert on the DOM).
Test S3 (all answered): the screen says "done for this week" and offers nothing else to tap.

### 4. Posting the spot check (only numbers)
A weekly timer unit of the scorer user runs after the week closes: take #3188's list (N from the phase-1 schema, start 5), write `/run/pain-rewards/spotcheck.json` = `{"week": "2026-W52", "cards": [3101, ...]}`. The human channel is the S2 screen above; nothing else is posted to GitHub, chat or the board (a card number in a public place tells an agent which card is sampled). The pick runs after the week closes and is stratified by size (#3188 owns that).
Test: the written file has only integers and the week key; a mutation that adds a `title` key fails the schema test.

### 5. The answer path
A tap sends `{"week", "card", "answer", "nonce"}` signed with a key the main uid cannot read (the plan's "signed message to the scorer's own endpoint"). The scorer verifies the signature, appends the answer to its chain (so it cannot be edited later), and rejects an unknown card, an old week or a repeated nonce. Final answer = the last one inside the 10 minute change window. Test: a forged signature, a card not in the week's list and a replay each get a refusal and no chain line.

### 6. A problem answer opens a manager card
Rule: a `problem` on card C is compared with what the four scores said about C's week. If the scores rated that week well (safety 0 open cases, no mismatch, fix runs per merged under the median), the scorer writes `trust-down` for the score that missed it and opens a manager card "Spot check: problem on #C (scores rated it well)". If they did not rate it well, the card is "Spot check: problem on #C" and nothing lowers trust. The card body has the card number, the week and which scores were good; no scores of other weeks. A card for the same (week, card) opens once. The card is made by a script run as the scorer user with its own token path (no new boundary: the board already takes manager cards), and goes to the manager, not to workers.
Test: problem on a well-rated card -> one manager card with trust-down; the same answer sent twice -> still one card; ok -> no card.

## Cards (each names its files; parallel notes below)
Files are only the ones the card owns. "After" means it needs the other card merged.
- C1 Scores in score.json: `modules/pain/scorer/tick.py`, `modules/pain/tests/` (new test). Merge `split` into the published data; add the no-sum schema test. Independent.
- C2 Spot-check file: `modules/pain/scorer/write-spotcheck.py` (new), its test, `modules/pain/scorer/pain-spotcheck.service` and `.timer` drafts. Uses #3188's picker. Independent of C1.
- C3 Answer receiver: `modules/pain/scorer/receive-answer.py` (new), its test. Chain append of answers. After C2 (reads its week file).
- C4 Problem card: `modules/pain/scorer/open-spotcheck-card.py` (new), its test. After C3.
- C5 Reader: `modules/pain/scorer/report-reader.py`, `modules/pain/scorer/pain-report-reader.service`, `modules/pain/scorer/pain-report.sysusers.conf` (all new), its test, extend `modules/pain/install-pain-scorer.sh` copy list and its test. After C1.
- C6 App screens: `modules/comms-app/serve-comms-app.py`, `modules/comms-app/app.js` or the page files it names, `modules/comms-app/tests/test_serve_comms_app.sh`, `modules/comms-app/tests/take-screenshots.py`. After C5 (the reader's JSON) and C3 (the answer endpoint); runs `tools/check-comms-app-browser` first (worker-notes #670). Screens S1 and S2 can be split into two cards if the diff passes 400 lines.
- C7 R7 steps file: `wiki/queue/NNNN.steps` and `wiki/queue/allowlist.d/NNNN.txt` (numbers from the card). After C5. Needs approval.
- C8 Docs and inventory: `modules/pain/README.md`, `wiki/inventory/dependencies.md`, decision 0212 note. After C5 and C6.
Parallel: C1 and C2 together; then C3 and C5 together; C4 after C3; C6 after C3 and C5; C7 after C5; C8 last. Two cards never edit the same file at the same time (C5 and C7 touch different files; C6 owns the comms-app files alone).

## R7: approval step, exact commands
Written as `wiki/queue/NNNN.steps` by C7 (the card that makes the steps file). The user taps approve once in "Needs approval". The gate re-checks each SHA at the grant.

Each line of the steps file, written out (the queue runs them as they stand: one file per `gsu-file` line, then the installer; format from [approval-queue.md](../howto/approval-queue.md)). The installer is new in C5, so it is installed with its own pinned line first, like `retire-old-system.sh` in `wiki/queue/2148.steps`. Steps lines cannot hold variables, so C7 makes them with this snippet (short variables keep each line within 38 columns; run in a clone after `git fetch`):

    M=modules/pain
    S=$M/scorer
    O=/opt/claude-setup
    I=install-pain-report-reader.sh
    B=origin/main
    pin() {
     git cat-file -e $B:$1 || return 1
     H=$(git show $B:$1 |
      sha256sum | cut -d' ' -f1)
     echo "gsu-file $1 $O/$1 $H"
    }
    pin $S/report-reader.py
    pin $S/pain-report-reader.service
    pin $S/pain-report.sysusers.conf
    pin $M/$I
    echo $O/$M/$I

The SHA is the sha256 of the blob on origin/main, which is what the gate checks (approval-queue.md: "SHA256 must equal the hash of that blob on origin/main"); a hash of the working copy is wrong if it differs from main. The `cat-file -e` check matters: without it a path missing on main prints the hash of empty input (`e3b0c442...`) and no error. The resulting lines, with H1 to H4 the four printed hashes:

    gsu-file modules/pain/scorer/report-reader.py /opt/claude-setup/modules/pain/scorer/report-reader.py H1
    gsu-file modules/pain/scorer/pain-report-reader.service /opt/claude-setup/modules/pain/scorer/pain-report-reader.service H2
    gsu-file modules/pain/scorer/pain-report.sysusers.conf /opt/claude-setup/modules/pain/scorer/pain-report.sysusers.conf H3
    gsu-file modules/pain/install-pain-report-reader.sh /opt/claude-setup/modules/pain/install-pain-report-reader.sh H4
    /opt/claude-setup/modules/pain/install-pain-report-reader.sh

(These five lines are the steps file itself, so they are longer than 38 columns; the queue runs them and nobody types them. The snippet above is what a person types.) C7 also adds, in `wiki/queue/allowlist.d/NNNN.txt`, an allowlist line for the installer (no arguments) and `file-prefix /opt/claude-setup/modules/pain/scorer/ 0755`: the allowlist has that prefix only for `modules/pain/`, and the gate never creates a folder deeper than a prefix. The installer copies the unit to /etc/systemd/system/, installs the sysusers file, runs `systemd-sysusers` for it, and enables the unit. It refuses to add any login user to pain-rewards.

Verify (run as the main user and as root, shown on the card):

    id pain-report
    id "$USER"
    U=pain-report-reader
    G=SupplementaryGroups
    systemctl show $U -p $G
    F=/run/pain-rewards/score.json
    test ! -r $F

Expected: `id pain-report` lists `pain-rewards`; `id "$USER"` does not; the unit shows `SupplementaryGroups=pain-rewards`; the last test exits 0 (the main user cannot read score.json). The server-changelog row records: when, who, these four outputs, "In script? yes (C5 installer)".
Undo: revert the unit and sysusers file, `systemctl disable --now pain-report-reader`, `userdel pain-report`.
What leaves the box: nothing. The reader has no network.

## Decisions for the manager
- D1: reader visible to the main uid or a second app instance (section 2). Default (a), noted weaker.
- D2: N for the spot check (start 5) and the 10 minute change window; fixed in C2 and C3 with tests.

## Risks
- The weekly tap is a chore for the user; cut N, never to zero (parent plan).
- Showing card numbers in a screen the agents can open leaks the sample; S2 therefore lives behind the same reader as S1.
- Gaming: an agent could farm easy cards; stratification by size is #3188's job and is checked there.
