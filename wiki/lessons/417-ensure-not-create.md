# Lesson: when a job creates a record every run, make it "find or create", not "create" (#417)

The card asked that every manager task gets an issue, including scheduled jobs (deep GitHub review every 6 h, daily board lint). A plain `board add` per run would open four "Deep GitHub review" issues a day and flood the board. `board ensure TITLE` returns the open card with exactly that title, or opens one. Recurring jobs then share one card while it is open; once it is closed, the next run opens a fresh one, so the history still shows each period.

Second point: the fallback when the board is down keeps the old behaviour (the task line is refused, exit 2) instead of writing a line with no card. A task line without a card is exactly the state the card wanted gone.

Check: run the same `ensure` twice and count issues (tests/test_board.sh E3); close the card and run it again (E4: a new one).
