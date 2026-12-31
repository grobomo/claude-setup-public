# Plan: alarms panel that reads at a glance on a phone (#4494, part of #1728)
<!-- Index: Alarms panel on a phone (#4494) || one bordered card per alarm, short title, details on tap, grouped repeats -->
Topics: comms-app wiki-and-docs

Status: draft 2026-12-31. Plan only, no code (the request-numbers card is changing the app file). Builds on [alarm-owners](alarm-owners.md) (#4458: owner and state), [alarm-severity](alarm-severity.md) (#3986: levels) and [alarm-resolution](alarm-resolution.md). Read first: [ux-principles](../ux-principles.md).

## Ask (user, 2026-12-30, 21:16 CST)

"I can't really tell where one ends and the next begins."

## Today

`worker_alarm()` in modules/comms-app/serve-comms-app.py runs `tools/worker-alarm show`, keeps up to 10 lines of 300 characters, and returns `{"state", "lines"}`. The client function `alarmchip(A)` draws each line as a `div.cr` inside `#stopbar`, next to the Stop all and P0 buttons, prefixed "Alarm: ". Lines are plain text, cut with an ellipsis, with no border, no gap, no level, no owner, and a full URL can show. This is the cause of the complaint: nothing marks the start or end of one alarm.

## How I read the card

[alarm-owners](alarm-owners.md) already designs a block with an Owner line, the three states and an `items` list next to `lines`. This plan does not redo that. It adds what that page leaves open: the phone layout of the list, short titles, details on tap, severity order, grouping of repeats, and where the panel sits so the buttons never cover it. The data card here must therefore build the owner fields only as far as #4458 card 1 exists; until then the owner is "nobody" or "standing: manager".

## Design

One alarm, one card:

```
+------------------------------------+
| claude4: PR stuck 12 h        [3]  |
| owner: nobody             new 34m  |
+------------------------------------+
        (gap of 0.6em)
+------------------------------------+
| RETIRED-KEY x93               [2]  |
| owner: manager (standing)          |
+------------------------------------+
```

- Each alarm is its own element with a 1 px border (`var(--line)`), padding, and a gap below. A left border 4 px wide carries severity: level 4 and 3 use `var(--stop)`, level 2 amber, resolved grey. Colour is never the only signal: the level number sits at the right edge in words-and-number ("3"), as the red-only-for-danger rule requires (#969).
- Line 1 is short and bold: `WHO: WHAT` such as "claude4: PR stuck 12 h". Cut at 38 characters on the server, never by CSS ellipsis alone. Line 2 is owner and state from #4458 ("owner: nobody", "being worked: held for P0 #M").
- Details sit behind a tap on the card (a real `details`/`summary` element, so the phone and a screen reader both know it opens): the full plain sentence, first seen, the runbook row, the exact source line. Only one is open at a time.
- Short links: a PR or card is "PR 3832" or "#4494", a link whose text is that and whose target is the app's own view; a full URL never shows in the title or the details text (the server strips `https://...` to its short form).
- Order: level high to low, then oldest first (the open point in alarm-severity, decided here: oldest first, because the oldest is the one most likely forgotten). Resolved cards come last, grey, for 1 h (alarm-owners).
- Grouping: lines with the same key family and cause fold into one card with a count: "RETIRED-KEY x93". The group's details list the items. Group on name plus cause, not name alone, so a second unrelated outage is never hidden in a group (Prometheus Alertmanager grouping advice, cited in alarm-owners; r/devops opinion in alarm-severity). A group is at least 3 lines, as in alarm-owners.
- Layout: the alarm list is its own panel under the Stop all and P0 bar, in normal flow, with its own scroll area (`max-height`, `overscroll-behavior:contain`). The Stop all and P0 buttons stay in `#stopbar` above it and are never `position:fixed` over the list, and the list never sits in the same flex row as them (today `#stopbar .alarm` shares the row, which is why a long alarm pushes the buttons). The panel shows "OK" in one quiet line when there are no alarms. Little chrome above the first card (#956): no heading when there is one alarm.
- Touch targets are at least 44 px high (existing rule); a card's summary row is the target.
- The server keeps `lines` so an older client still works; the new list is `items`.

## Row format (the JSON)

Each item: `{"key", "level", "title", "owner", "state", "age", "count", "detail", "link"}`. `title` is at most 38 characters and ASCII. `link` is `{"text": "PR 3832", "href": "..."}` or null. Titles are built by a table from alarm key family to a title template, so a new key falls back to the first 38 characters of the line (never an error, never empty).

## Research (rule 7)

Reddit: no access here; asked via broker below. Opinion from vendor and standards docs (not Reddit):

- Show one line of what-and-who first with detail on demand, group duplicates and show why they were grouped (Rootly and New Relic pages, linked from alarm-owners). Supports title plus tap for details and the count.
- Show severity by more than colour: add a number or word (WCAG 2.2 success criterion 1.4.1, use of colour, w3.org/WAI/WCAG22/Understanding/use-of-color).
- Use a native disclosure element for show/hide (MDN `details` element).

GitHub search (second search): existing projects such as Alertmanager UI and Grafana are desktop paging stacks; none fits a 390 px phone panel with our keys, so nothing is adopted and no rule 6 review is needed (an idea is borrowed, no code).

## Build cards (each one PR; none starts before #4458 card 1 if it needs owners)

1. Structured alarm list. Files: modules/comms-app/alarms_view.py (new, pure function: lines + facts -> items), modules/comms-app/tests/test_alarms_view.py (new), one line in `worker_alarm()` adding `items` (the only edit to serve-comms-app.py; do it after the request-numbers card merges, to avoid a conflict). Done when: for the 5 alarms of the user's screenshot (STUCK PR, OLD PR, RETIRED-KEY x93 as 93 lines, LOW-SUPPLY, ROUTER ERRORS) it returns 5 items, ordered by level then age, the 93 lines folded to one with count 93, every title at most 38 characters ASCII, no "http" in any title; a mutation that drops the grouping FAILS the test.
2. Client render. Files: modules/comms-app/serve-comms-app.py (the `alarmchip` function and its CSS: a new `alarmlist` function, `#alarms` panel below `#stopbar`), modules/comms-app/tests/test_alarm_cards.py (new). Done when: `items` present draws one bordered card per item with a gap and a tap-to-open detail; `items` absent falls back to today's lines; the buttons are outside the list element; run `tools/check-comms-app-browser` before the push (worker-notes #670). Needs 1.
3. Browser test and screenshots. Files: modules/comms-app/tests/test_alarms_panel_phone.py (new), the screenshots under the test's output directory (kept as run artifacts, not committed). Done when: at 390x844 with the 5 alarms, each card is its own box (bounding boxes do not overlap and the gap between neighbours is at least 6 px), no card is wider than the viewport, the Stop all and P0 buttons are fully visible and do not overlap any card at scroll top and scroll bottom, one tap opens a detail, and the screenshots are saved; a mutation that removes the gap FAILS. Needs 2.

Order: 1, then 2, then 3. Cards 2 and 3 may be one PR if the diff is under 400 lines. Cards 3 and 4 of [alarm-owners](alarm-owners.md) (owner text in the app, bounded blocks) are replaced by cards 2 and 3 here for the layout; the owner text stays theirs.

## New ux principle

Added to [ux-principles](../ux-principles.md): "One alarm, one bounded card" with the test in card 3.

## Open risks

- Titles from a key table drift when worker-alarm adds a key. Mitigation: the fallback (first 38 characters) plus a test that every key in `tools/worker-alarm` has a table row or the fallback.
- The alarm lines are built inside serve-comms-app.py's big inline page; card 2 grows that file. Keep the render in one function.
