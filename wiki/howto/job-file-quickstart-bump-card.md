# Job: file-quickstart-bump-card
<!-- Index: Job file-quickstart-bump-card || daily card when the customer quickstart pin lags main (#4412) -->

- Does: runs modules/vps-builder/check-quickstart-pin; when the guide or builder files differ from the pin it files one card "Customer quickstart pin: bump to main" with the paths and the main sha, label assign-of-1199 (env QP_CARD changes N).
- Why a card, not a push: every new pin then lands in a worker PR with the quickstart tests.
- When: daily 05:10 Chicago time (timeout 120 s).
- Reads/writes: fetches origin/main in the clone; adds at most one card; files nothing while an open card has that title.
- Test by hand: `modules/clock/user-jobs.d/file-quickstart-bump-card --dry-run` prints the card and files nothing.
- Turn off: delete modules/clock/user-jobs.d/file-quickstart-bump-card.json.
