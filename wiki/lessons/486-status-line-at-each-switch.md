# Lesson: update the status line at every switch

On 2026-12-14 my task line said "#450 approval queue" for about 2 hours. In that time I merged three PRs, ran a spike for #453 and specced #463. The user saw a frozen status and asked (#486) what was taking so long.

- The status line is the user's only live view of the manager. A stale line reads as "stuck", even when work is moving.
- Rule: every time I switch cards, run `tools/doing "#N phrase"` first, then start. Merges and replies count as switches.
- Check: the app's manager bubble names the card I am working on right now.
