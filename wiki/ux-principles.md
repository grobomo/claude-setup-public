# UX principles for apps I build
<!-- Index: UX principles for apps (read before building any UI) -->

Like [lessons.md](lessons.md), but for app and web design. Read it before building or changing any user interface (the comms app, artifact pages, anything with buttons). Each principle names the issue it came from and how to test it.

## Every tap shows feedback within 100 ms (#145)

A tap that changes nothing on screen for a second looks like a missed tap, so people tap again. Show the result at once ("optimistic UI"), then confirm with the server; undo the change and show an error if the server says no. While waiting, mark the control as busy (a pulse or a spinner). Skip the optimistic step for destructive or irreversible actions: show "working..." instead.

Why 100 ms: the long-standing limit for a response to feel instant ([Nielsen via InformIT](https://www.informit.com/articles/article.aspx?p=1272554); [O'Reilly, High Performance Mobile Web, ch. 8](https://www.oreilly.com/library/view/high-performance-mobile/9781491912546/ch08.html); [Simon Hearne, optimistic UI](https://simonhearne.com/2021/optimistic-ui-patterns)).

Community opinion (Reddit, not official docs): move the toggle to its new state first, then show the pending cue; a pending look close to the final look makes a failed save less jarring; tell screen readers the state too, e.g. `aria-pressed` ([r/webdev](https://reddit.com/r/webdev/comments/1lae6ql/toggle_switch_with_intermediate_loading_state/)).

Test: in the browser test, hold the server response (Playwright `page.route` that does not answer yet) and check that the control changed anyway; then answer with an error and check it is undone. Example: the pin check in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

Optimistic state must survive redraws (#248). If the page redraws from server data (a poll, a reload after the post), keep a list of changes in flight and re-apply them on every redraw until the data shows them, with a time cap. Otherwise the change flickers back: the suggestion buttons came back after a good post because GitHub did not list the new comment yet. Test: answer the post with success but leave the comment out of the issue data, wait past the reload, and check the buttons are still hidden; then add the comment and check the pending bubble turns into it.

## Respect "reduce motion" (#133)

Every animation gets an off switch under `@media (prefers-reduced-motion:reduce)`. The feedback must still show without motion (a state or color change, not only a pulse).

Test: emulate `reduced_motion="reduce"` and check `animationName` is `none`.

## Phone first

The user reads on a phone. Tap targets at least 44 px ([Apple HIG](https://developer.apple.com/design/tips)); no hover-only controls; nothing that needs a desktop. Plain text links count: the back link on the sub-pages (Stats, Activity, Alerts, Live, Schedule) is 44 px tall (#1008). Test: UW1 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh).

## Text boxes grow with the text (#179)

A fixed two-line box hides most of a long reply, so editing means scrolling inside a tiny window. Let the box grow with its content up to a cap (30% of the screen), then scroll inside it; shrink it again when it is emptied. Measure only when visible: a hidden box reports height 0.

Sticky bars must not eat the reading area (#280). On the issue page the header and the reply bar stay on screen, so together they must leave room for the comments: cap the header (20% of the screen) and the reply bar (45%), each scrolling inside itself. Test: open an issue, fill a tall reply, check the comment area is still at least 20% of the screen.

Test: type 30 lines, check the height grew and stayed under the cap; clear, check it shrank.

## The app title goes home (#208)

Tapping the app's name at the top takes you to the main list from any view, closing whatever is open on top of it. People expect this from websites, where the logo or site name links to the home page ("Website Logos Should Link to the Homepage", [Nielsen Norman Group, Homepage Links Remain a Necessity](https://www.nngroup.com/articles/homepage-links/)). The same article warns that not every user knows this convention, so the list keeps its other ways back (the x and Back buttons). If the title still shows above a sheet, a tap there counts too: do not let the backdrop swallow it.

Keep the title visible on full-screen views too (the issue page), so the way home is always on screen. On the list itself, where there is nothing to close, a tap refreshes the list: a tap that does nothing reads as broken (user feedback on #208).

Test: open an issue (follow a link inside it, so the back stack is not empty), tap the title, check the sheet is closed and that the next back does not reopen the old issue. Example: the #208 check in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

## One speaker, one color (#216)

The receptionist's chat bubbles and Claude's comments in the issue popup are both "the agent talking", so they share one background. Different grays for the same speaker make the reader wonder whether the two mean different things. Nielsen's heuristic 4, "Consistency and standards": users should not have to wonder whether different words, situations, or actions mean the same thing ([Nielsen Norman Group, 10 usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/)). Set the color once, as a CSS custom property (`--chat` in the comms app), and point every view at it; a hex copied into a second rule drifts the next time one of them changes (#137 set the chat gray only in a dark-mode chat rule, so the popup kept the old one).

The conversation view keeps its own bubble look (#88), so it was left alone.

Test: unit test checks the hex appears once in app.css and both views use `var(--chat)`; the browser test compares the computed background of a Claude comment in the popup with a receptionist bubble, in light and dark. Example: the #216 checks in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) and [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

## Feedback carries its context (#212)

A feedback note says "this is broken", and the reader then has to guess where. The feedback form now remembers the page it was opened from and adds a "From page:" line plus the visible page text (folded in a `<details>` block, capped at 4000 characters). A checkbox, on by default and shown only on the feedback form, lets the sender leave the page text out when it holds something they would rather not post. No screenshot: the text is searchable, small, and needs no extra permission. Issue templates exist for the same reason: to collect context up front instead of asking for it later ([GitHub, issue forms](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms)).

Test: unit tests check the checkbox and that only feedback mode fills it (FB1), and that the body gets the page line and the 4000 cap (FB2); the browser test sends feedback and checks the body, and checks the + form neither shows the box nor attaches the page. Example: [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh), [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

## Title-row controls share one rule (#215)

Buttons in the title row look and line up alike because they use one CSS rule (`#new,#refresh,#gear,#chattab` in the comms app), not a size per button. A new title-row button joins that rule and only adds what it really needs (the chat button: `width:auto` for its text). A button the user wants on every page goes in the title row by default, not behind a step (the chat button used to show only after minimizing the chat). Apple's guidance asks for controls in a bar to be consistent in size and look ([Apple HIG, Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)); Nielsen's heuristic 4, consistency and standards, is the general rule ([Nielsen Norman Group](https://www.nngroup.com/articles/ten-usability-heuristics/)).

Test: the unit test checks the button is in the shared rule and has no position of its own (CB3); the browser test checks the button is visible on a fresh load, its vertical center and height match the refresh button within 1 px, and the title row does not overflow at 390 px. Example: [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

## Button colors pass contrast, from one place (#236)

Buttons with white text need a contrast ratio of at least 4.5:1 (WCAG 2.2, 1.4.3 Contrast (Minimum), [w3.org](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)). The old yellow "maybe" button (#a8862a) was 3.4:1 and failed; the user also found it unpleasant to look at. The answer buttons now take the user's palette (grass green, oak-leaf brown, bark brown from their photo): `--yes` #2e5e34 (7.6:1), `--mid` #7a5535 (6.6:1; was #93602f, "too yellow", toned down to a forest brown, #236), `--no` #5c4033 (9.4:1), set once on `body` like `--chat` (#216). Compute the ratio before choosing a color, not after.

Test: R8 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) checks the variables are used and the hex appears once; [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) compares the computed button colors in light and dark.

## Fold headers are real buttons (#228)

A tap on a status group header in the comms app folds its cards; another tap opens them. The header stays on screen with the number of cards and a chevron (pointing right when folded, down when open), so a folded group is never mistaken for an empty one. It is a native `<button>` with `aria-expanded`, the WAI-ARIA disclosure pattern: "The element that shows and hides the content has role button", `aria-expanded` is true when the content shows and false when hidden, and Enter and Space toggle it ([W3C ARIA APG, Disclosure](https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/)). A native button gives the role and both keys for free; a clickable `<li>` would give neither. The fold is remembered across refreshes and reloads (`localStorage`), and the tap target is 44 px high (see Phone first).

Test: FD1-FD3 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test folds a group with Enter, checks its cards hide while another group stays, the count and marker show, the fold survives a reload, and a tap opens it again ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Lists that grow on scroll say where they end (#234)

The recents view loads 10 rows, then the next 10 when its end comes into view, up to 100. The line under the list always says what is happening: "loading more...", "End of recents (N)", or an empty-state sentence that tells the user how rows get there ("Issues you open, or name as #N in chat, show here."). A blank area at the bottom looks like a stalled load. After each page, check again whether the end is still on screen: on a tall screen a short page never scrolls, so a scroll listener alone would never load page 2. NN/g names two infinite-scroll failures this guards against: users get confused "when there is no indication that additional content is loading", and the "illusion of completeness" (they think the list ended while more is still coming) ([Nielsen Norman Group, Infinite Scrolling](https://www.nngroup.com/articles/infinite-scrolling-tips/), checked 2026-12-12).

Test: RE8 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test taps the clock, checks the opened issue is first and rows are 44 px, scrolls until "End", and checks there are exactly 100 rows ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Every swipe has a button; bulk clears have Undo (#233)

On an Updates card, swipe right opens the issue and swipe left marks it done, but each card also shows Open and Done buttons (44 px). Gestures are hidden: users miss them, so they may only be shortcuts, never the only way (r/UXDesign thread on swipe discoverability, via quarantine; community opinion, not docs). Done and "Clear all" act at once and show an Undo bar for 5 s; the save waits until the bar closes, so Undo needs no server call. Leaving the page saves at once (`keepalive`), so nothing is lost. Material Components: snackbars "disappear either after a timeout or after a user interaction" and "can also offer the ability to perform an action, such as undoing an action that was just taken" ([material-components-android, Snackbar.md](https://github.com/material-components/material-components-android/blob/master/docs/components/Snackbar.md), checked 2026-12-12).

Test: UF5 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test checks the buttons are 44 px, Done hides a card and Undo brings it back with no request, swipe left saves exactly once after 5 s, Clear all says "2 cleared", and swipe right opens the issue ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## System status stays in view while scrolling (#251)

Claude's status lines (what it is doing now) stick under the title, links and search bar, so a long scroll never hides them. If search hides on scroll, they move up to sit under the links. This follows heuristic 1, "visibility of system status" (see Further reading).

Test: FS1 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test checks the status top equals the search bottom when scrolled, and the links bottom with "Hide search bar" on ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Status rows stay still: "..." and tap for all (#255)

Each Claude gets one status block of 2 rows. A row too long for the screen ends in "..."; a tap on the status area shows all the text, wrapped; another tap brings back the 2 rows. The area is a real button (`role=button`, `aria-expanded`, Enter and Space), see Fold headers.

History: v1 scrolled long rows like a news ticker. The user found it "way too distracting" and asked for it static (2026-12-13). Lesson: text that moves by itself pulls the eye away from the list; WCAG also lists "scrolling stock tickers" as moving content that needs a way to stop it ([Understanding SC 2.2.2](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html)). Prefer still text plus tap-to-expand. Status text is .9em (v1 at full size was "too big"; .8em before #255 was too small).

Test: FS2 and CS7 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test checks the long row is cut with "...", no animation runs, the size is .9em, a tap opens it and a second tap closes it ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Open a thread where the reader left off (#257)

An issue with unread Claude messages opens with the oldest unread one at the top, just under the sticky header, so the reader does not scroll up to find their place. Unread uses the same rule as the red dot (#127), so the dot and the scroll never disagree. Earlier pages load first if needed; nothing unread keeps the old place (the newest message at the bottom). Opening still marks the issue read, as before. The position (oldest unread at the top, or the bottom when nothing is unread) is held while late pictures load and while the thread box resizes (the page header settling its height, #368), until the reader touches the thread.

Test: OU1 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); `oldest_unread` in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) checks some unread (marker 150 messages back), all unread, and nothing unread; OU2 and the #368 step (header grows after the open: still at the bottom) check the hold on resize.

## One worker, one color (#265)

Each worker has one color everywhere it shows up: claude2 gold (was red, #969), claude3 blue, claude4 green, the manager (`claude`, titled "Manager") purple. Its status block and every card it works on now (the Now rule, #219) get that background plus a solid offset shadow bottom-right (a hand-drawn, sketch look). Unassigned cards stay plain. This extends "One speaker, one color": the same color always means the same worker. The map lives once in app.css (`[data-w=NAME]` sets `--wbg`/`--wsh`; the hex values are tokens on `body` and `body.dark`).

Contrast: card text (`--fg`, `--muted`) on each background is at least 4.5:1 (WCAG 2.2 SC 1.4.3, [w3.org](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)); the shadow against the page is at least 3:1 (SC 1.4.11 Non-text Contrast, [w3.org](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)). In dark mode a shade darker than a dark card would vanish, so the dark shadow is the strong tone of the hue instead (still at least 3:1 on the page).

Test: WC1-WC6 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) with [check-worker-colors.py](../modules/comms-app/tests/check-worker-colors.py) (ratios, map, hex once); the browser test checks the claude2 card and block computed colors and shadow, the purple Manager block, and a plain card, in light and dark ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Red means danger only (#969)

Red and near-red hues are reserved for danger: Stop all, P0, alarms, failed checks. No worker or manager color (card background or edge, light or dark) may be within 40 degrees of hue of the Stop all red (`--stop`, `--danger`, `--danger-fg`). Otherwise a normal status looks like an alarm (UX walk finding 14, #950). Grays have no hue and are exempt. Decision: [0093](decisions/0093-red-means-danger-only.md).

Test: WC10 and WC11 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) (mutants: a worker edge recolored to orange or pink must fail) with the hue check in [check-worker-colors.py](../modules/comms-app/tests/check-worker-colors.py); the browser test checks the gold claude2 block and the purple Manager block in light and dark.

## Tokens only (#217)

Colors, font sizes and corner radii in app.css come from named tokens on `body` (`--accent`, `--fs-s`, `--r-m`, ...), never raw values. A raw `#888` here and `#8a8a8a` there is how seven pages drift apart; a token changes every page at once. Big design systems enforce the same rule with a lint: Mozilla's `use-design-tokens` ([Firefox Source Docs](https://source.firefox.dev/docs/code-quality/lint/linters/stylelint-plugin-mozilla/rules/use-design-tokens.html), checked 2026-12-13), Shopify's stylelint-polaris ([polaris.shopify.com](https://polaris.shopify.com/tools/stylelint-polaris/rules)). Plan: [ui-tokens.md](plans/ui-tokens.md).

Test: TK1-TK5 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) with [check-app-css-tokens.py](../modules/comms-app/tests/check-app-css-tokens.py): a raw hex, a font size or a radius outside the scale fails; a deliberate exception needs a line with a reason in the allow-list.

## An icon keeps its spot on every page (#217)

A control that shows on every page sits in the same place on every page. The chat button sits just left of "?" on the list; on the sub-pages (Your time, Activity, Schedule, Sketch) it used to float in the middle of the title row, because the icon group is centered (#162) and there it holds only one icon. Sub-pages now push their title icons to the right (`body.hashelp:not(.list) #hicons`); the list keeps its centered group. Room for "?" must reach every title: the Receptionist page's `#chathdr h1{margin:.3em 0}` (an id rule) beat `body.hashelp h1{margin-right}`, so its right-aligned "+" slid under "?"; it now has its own `body.hashelp #chathdr h1` margin. Nielsen's heuristic 4, consistency and standards: "users should not have to wonder whether different words, situations, or actions mean the same thing" ([Nielsen Norman Group](https://www.nngroup.com/articles/ten-usability-heuristics/)).

Test: UI1 (CSS rule) and the browser test: on every page, the gap between the last visible title icon (chat; "+" on the Receptionist page) and "?" is 0-32 px ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py), `chat_by_help`).

## No crowding unless asked (#217)

One control per row unless the user asked for a packed row (the reaction row under each message is one line on purpose, #94 #121). Links and buttons each get a 44 px tap area (see Phone first) and reuse an existing button rule instead of the browser default. Found in the screenshot pass: the two Settings links ran together on one line with no gap ("Activity log (who did what)Browser live view"), and "Follow phone text size" was an unstyled browser button in a small font. The links now each fill a 44 px row; the button joins the outline-button rule (`.uclr,.ubtns button,#tsreset`).

Test: UI2 (CSS rules) and the browser test: in Settings the reset button has the body font size and is at least 44 px high, both links are at least 44 px high and the second starts below the first.

## A remove button on a thumbnail stays off its center (#512)

A small remove "x" on a picture thumbnail keeps its 44 px tap area (see Phone first) but shows only a small circle, and the tap area hangs over the thumbnail's corner, so it covers a corner and not most of the picture, and a tap on the picture's center never removes it. Found in the #243 screenshots: two 44 px circles covered most of each 68 px thumbnail. The thumbnail has a minimum size (64 px) so this holds at the smallest text size, and the gap between thumbnails is at least the overhang, so an x never lies over its neighbor.

Test: CP12 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) (CSS rules) and the browser test in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) (`chat_pictures`): the x is at least 44 px and `elementFromPoint` at the thumbnail center is the picture.

## A mode says so and has a way out (#384)

When a tap stops doing what it usually does (the P0 pick mode: a card tap picks the card instead of opening it), a bar that stays on screen names the mode ("Tap the card to make P0") and holds a Cancel button; tapping the mode's own button again also cancels. The picked item reacts at once (it darkens for about 1 s) so the user sees which card took the tap. A mode the user cannot see is how a tap "opens nothing" and looks broken. Nielsen's heuristics 1 (visibility of system status) and 3 (user control and freedom: a clearly marked exit), see Further reading.

Test: PU2, PU4, PU5 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test enters pick mode, checks the prompt shows, Cancel hides it, a picked card is darkened and the issue does not open ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py), `p0_mode`).

## One approval for many (#450, #459)

When several things wait on the same person for the same kind of yes, give one ask that lists them all, not one ask each. The ask names every item and what it will do, so the single yes is still an informed one. Many small asks tire the user into tapping without reading; one honest list does not. An empty queue shows no ask. Nielsen's heuristic 7, flexibility and efficiency of use ([Nielsen Norman Group](https://www.nngroup.com/articles/ten-usability-heuristics/)). Decision: [0063](decisions/0063-pending-approval-status.md); how-to: [approval-queue.md](howto/approval-queue.md).

Test: with 3 cards in Pending approval the user sees exactly one ask, listing 3 cards and their steps; with 0 cards there is none; adding a card after the ask does not change what the yes runs.

### Do not re-ask, but compare the question, not only the buttons (#472)

The secretary refuses the same ask on a second issue within 24 h (#420). Generic buttons ("merge|problem", "ok|problem") are on many different questions, so buttons alone over-refuse. It now refuses only when the buttons match AND the question text matches (marker, sender tag, links and numbers removed, lowercased; difflib ratio >= 0.8). The same-issue "already answered" refusal is unchanged.

Test: two issues with "merge|problem" and different questions: both post. Same question with other PR numbers: the second is refused.

## When the UX walk runs (#961, part of #914)

The manager walks the todo app on a phone-sized view at two times: once a week (Monday 09:00 Chicago, `ux-walk.timer`), and after big UI changes (a deploy where `modules/comms-app/` changed by 300 or more lines since the last walk). Both only file ONE manager card "UX walk due (part of #914)" with `tools/file-ux-walk-card`; none while one is open. Closing the card marks the walk done. Test: `tests/test_file_ux_walk_card.sh`.

## A dialog owns the screen (#972)
While a form dialog (New issue, Settings) is open, nothing floats over it: the "?" help button is hidden (one CSS rule on `body:has(#newmodal/#setmodal not hidden)`, not per dialog). It sat on the dialog's x at 390 px. The issue sheet keeps "?" (#142). The help menu is opened from the page, so it is never over a dialog.

Test: [test_help_hidden_in_dialog.py](../modules/comms-app/tests/test_help_hidden_in_dialog.py) (CSS as text; mutated to display:block and FAILED); `no_help_over` in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) opens New issue and Settings at 390 px and fails if "?" is visible and touches the dialog box.

## Further reading

- [Nielsen's 10 usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/) -- "visibility of system status" is the first one.
- [UX Project Checklist](https://github.com/orepras/uxchecklist.github.io) (community, open source).

## A swipe deck picks; it never runs (#563)

The gsu review shows one step per card. Up approves and moves on, down goes back, left denies (asks why), right asks a question. Same rule as #233: every gesture has a 44 px button, because gestures are hidden. Two more rules: a swipe on a card that needs words (deny, question) opens a text box first and sends nothing until Send, so a slip costs nothing; the last card approves the plan only when every step is approved, and says so when it refuses. The exact command sits in a fold on each card: the summary is a Haiku line and may be wrong, the command is the truth. The deck only picks steps; the root run still needs gsu and a typed yes in the terminal.

Test: GS1-GS14 in [test_gsu_review.sh](../modules/comms-app/tests/test_gsu_review.sh); the browser test swipes each way on a 390 px phone, checks the buttons are 44 px and on screen, that back sends nothing and that a denied step blocks the last card ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## One deck, many kinds: same moves, same safety (#574)

The Verify review reuses the gsu deck (`deck.js`); a "kind" changes only the words and what each swipe means. Keep the same muscle memory across kinds: down is always back and sends nothing, a swipe that needs words always opens a text box first, and the safe, common answer is the first and green button. A deck that may have nothing in it says so ("No Verify cards to review.") instead of opening blank, and its bell entry hides at 0.

Test: the #574 block in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py): card order, skip sends nothing, left needs text before it posts, "Good, this can be closed" is first and green, each swipe posts the right text, empty deck message.

## Pick one of a few values: a native select (#577)

The priority chip on the issue page is a native `<select>` (P1-P4), not a custom drop-down. The phone shows its own picker, and keyboard, screen reader and focus work for free. W3C, first rule of ARIA use: "If you can use a native HTML element or attribute with the semantics and behavior you require already built in", use it instead of a re-purposed element with ARIA ([Using ARIA, rule 1](https://www.w3.org/TR/using-aria/#rule1), checked 2026-12-15). The chip keeps its look and gets a 44 px tap area (see Phone first). Picking the same value sends nothing; a failed save puts the old value back and says why. A value with its own flow (P0, #383) shows but is locked.

Test: PM1-PM8 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh); the browser test checks the menu is 44 px, the same value sends nothing and P1 sends one request ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Controls you use while scrolling stay reachable (#641)

On the list page the icon row (recents clock, updates bell, "Unread only") sticks under the search bar, so filtering or opening updates never needs a scroll back to the top. If search hides on scroll, the row moves up under the usage line. Only controls used often during a visit get to stick: every sticky row takes reading space, more so on a phone. NN/g: sticky headers "increase the discoverability of the elements in the header", but "inherently take up space on the screen that could be used for content", which "is even more important on mobile devices" ([NN/g, Sticky Headers](https://www.nngroup.com/articles/sticky-headers/), checked 2026-12-15). So status that only needs a glance shares a row instead of adding one: the alarm state is a chip at the left of the Stop all row, cut with "..." until tapped, and the buttons stay on that row at phone width.

Test: SU1 runs [test_sticky_ubar.py](../modules/comms-app/tests/test_sticky_ubar.py) (sticky CSS and offsets, chip placed before Stop all, not in the status block); the browser test scrolls the list and checks the row top equals the search bar bottom, and that the chip sits left of the buttons with every button on one row and on screen at 390 px ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Urgent one-tap actions float (#844)

A waiting deploy approval is time-sensitive and one tap, so its "Approve: NAME" buttons float at the top of the list page, pinned while you scroll: no scroll back up. They are at the top, not the bottom, because that is where the user expects them (#844: the bottom spot of #633 was wrong). The bar sits right under title and links (top = links row bottom) and covers no control: the usage row and the search rows are moved down by the bar height `--ah` (margin on `#usage`, plus `--ah` in the sticky tops), so `#usage` and the search box stay tappable while deploys wait. No page padding and no title shift: that moved the ? button under the chat panel (#844). #956 measures the first card top minus `--ah`; the 300 px limit is unchanged. An overlay was tried and failed: it hid the `#usage` tap on the phone. The bar is capped at 30% of the screen height and scrolls inside (#641); modals (z-index 10+) cover it. Empty, it takes no space. Only urgent, rare, one-tap actions float; anything used often goes in a sticky row (#641).

Test: AF1 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) (CSS: fixed under the links row, :empty hidden, max-height, `#usage` margin and sticky tops use `--ah`, no page padding); the browser test fakes api/approvals with 1 and 3 runs at 390 px, scrolls down, and checks the bar is fixed below the title, within the screen, at most 30% tall, its buttons are 44 px, the usage row starts below the bar and the search row stays right under it, `#usage` and the search box are the topmost element at their centre and a real tap on each works, the first card minus the bar is within 300 px, the ? is still the topmost element at its spot, and an empty bar takes no space; the #956 check (first card within 300 px) runs with the real endpoint ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## Chips never break inside a word (#680)
A status chip gets a minimum width (`flex-basis`) and, when its row is crowded, the full row. Use `overflow-wrap:break-word`, never `anywhere` or `break-all`. Test: at 390 px no chip line splits a word (take-screenshots.py, 7e).

## Navigation and a change control stay apart (#724)
On the issue page the Back (x) button and the priority chip sit in one header, and a tap meant for Back changed the priority. Rule: a navigation button and a control that changes data are each at least 48 px and at least 8 px apart, on separate rows when the width is short; no negative margins that let a tap target grow into a neighbour. WCAG 2.2 SC 2.5.8 (Target Size, Minimum) asks for 24 px targets or 24 px of spacing; these two use 48 px, the size the card (#724) asks for (it cites Material touch-target guidance; the Material and Android pages need JavaScript, so we could not re-check the number here), a step above the 44 px of the Phone first rule. The 8 px gap comes from the select's own `margin:8px 0` inside the flex row `#mrow`: a flex item's margin never collapses with the container's, so the float clearance of `clear:both` ([CSS 2.1 9.5.2](https://www.w3.org/TR/CSS21/visuren.html#flow-control)) cannot swallow it ([WCAG 2.5.8](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html), checked 2026-12-15). The chip is a native select, so a change already needs a second tap (pick a value); no extra confirm was added.

Test: HG1 runs [test_header_button_gap.py](../modules/comms-app/tests/test_header_button_gap.py) (CSS: no negative margin, 48 px, 8 px, row clears Back); the browser test measures both boxes at 390 px ([take-screenshots.py](../modules/comms-app/tests/take-screenshots.py)).

## An attachment that is not a picture shows as a chip, and a refusal says why (#774)
A PDF or text file has no thumbnail. It shows as a chip: the file name (cut with "..." when long, never wider than the screen), its size, and an x that is at least 44 px (same tap rule as pictures, #512). One picker offers pictures and files together, so the user never has to pick a "kind" first. A chip is faded while the file uploads. A file the app cannot take (wrong type, over 1 MB, rejected by the server) never becomes a chip and never fails silently: the message next to the picker names the file and the reason ("report.html: PDF or text files only"). Files are only ever downloaded, never opened inside the app.

Test: F14 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) (markup) and `file_attach` in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py): at 390 px the chips stay inside the screen, the x is 44 px, a refused file adds no chip and says why, x removes the chip.

## An idle reason must not contradict what the user sees elsewhere (#938)
A worker row said "no cards queued" while the list showed 22 cards under Queued (#823). Both were true to the code (the router meant "no card a worker may take"), but the user sees only the two screens side by side, so the row read as a bug. Rule: a reason text uses the same words and the same count as the screen it relates to. Here: "no worker cards; N queued: manager/blocked", N = the cards the list shows under Queued that lack worker-ok. When N is 0 the plain "no cards queued" is true and stays. No parentheses inside the reason (the idle line wraps it in one, and the now-why-line check expects a single pair).

Test: [test_idle_no_worker_cards.py](../modules/comms-app/tests/test_idle_no_worker_cards.py) builds a board with worker-ok, manager, blocked, unlabelled, Now, asked and PR cards, and checks the count (3), the row text and the N=0 text. Mutations that drop the "Needs" filter or invert the label test FAIL.

## Search shows only results (#908)
While the search box has text, the list page shows the matches and nothing else: the Scheduled tasks box is hidden (body class `srch`, the same pattern as the updates and recent views), and it comes back when the text is empty or the x is tapped. A box above the list pushes the first match down the small screen, and it has nothing to do with the query. Same idea as the updates and recent views, which already hide it.

Test: [test_search_hides_sched.py](../modules/comms-app/tests/test_search_hides_sched.py) (and, since #956, the status block hides too: `status_row`) checks the CSS rule and the filter() toggle (mutating either is caught); `search_hides_sched` in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) types in the box, clears it by text and by the x, in light and dark.

## Plain words, no variable names (#955)
Text the user reads says what it means in plain words: "Router is off", not "router off (ROUTE_ENABLED)"; "second server", not "VPS2". A variable or setting name may appear only in a tap-for-details place (a title or detail line). An icon button carries a short visible label (Recent, Updates); a button whose list is empty is hidden (a CSS `display` rule beats the `hidden` attribute, so add a `[hidden]` rule); a button is named for what it does ("Hide", not "X"); a card state is a filled chip, never a bordered box that looks like an input.

Test: PW1-PW4 in [test_serve_comms_app.sh](../modules/comms-app/tests/test_serve_comms_app.sh) (one per item; WA1 and SR1 check the words). Each was mutated back to the old text and FAILED.

## Little chrome above the first card (#956)
On a 390x844 phone the first card starts at y <= 300 px. The usage text, server rows, Stop all and alarm lines, the status banner (`#cstat`) and the Scheduled tasks box fold into one status row (`#usage`) that opens on tap and remembers its state; the alarm (count, red when on) and a "Stopped" chip stay on that row, so System status stays in view (#251). A jump to the status banner lands below the sticky bars (`scroll-margin-top` on the two jump targets, not `scroll-padding-top` on `html`: that made a click on the sticky refresh button scroll the page, #196). While the search box has text the status block is hidden (#908 for results only).
The wiki / sketch / chat link row under the title keeps 44 px tap targets (#1010): it has no padding of its own below, so the extra height is the row's only cost against the 300 px limit (first card top is asserted in the same `status_row` check, which also asserts each link is >= 44 px high).
Test: [test_status_row.py](../modules/comms-app/tests/test_status_row.py) checks the markup, CSS and JS as text; `status_row` in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) asserts first card top <= 300, status details, banner and Scheduled box folded by default, chip present, tap opens, `scrollIntoView` of the banner is not under the search bar, and the status block is hidden while searching and back after.
Same for the Schedule grid views (#1009): the repeats list ("every 1 h: job0" ...) folds into one row ("8 repeating jobs", a red "N FAILED" chip when one failed, #969) so the week, month and year grid starts at y <= 400 (the title, intro, view bar and range line above it take about 340 px, so 300 is out of reach without removing them); tap opens, remembered in `sjopen` (help.js).
Test: [test_sched_fold.py](../modules/comms-app/tests/test_sched_fold.py) checks the markup (mutant: list open by default fails); `calendar_grids` in take-screenshots.py asserts grid top <= 400 in 27a/27b/27c, chip, tap opens, state remembered.

## A disabled button looks disabled (#1151)
While a send runs, the Ask button is disabled, and it must look it: dimmed (opacity .45), `cursor:not-allowed`, and `aria-disabled="true"` next to the native `disabled` (one helper, `qbusy`, sets both so they never drift apart). A button that keeps its full color while it ignores taps reads as a missed tap (see "Every tap shows feedback", #145). Disabled controls are exempt from the contrast rule (#236).

Test: [test_ask_disabled.py](../modules/comms-app/tests/test_ask_disabled.py) checks the CSS and that every change goes through `qbusy`; the 6d-chat-sending step in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py) (390 px) asserts aria-disabled, opacity < .7 and cursor not-allowed while the send is held.

## A brief says where it came from and how old it is (#1773)
A session started by hand gets a brief from the hub, or from the local mirror when the hub is down. The second line always names the source ("Source: hub, live" or "Source: mirror, 7 min old"), and when there is none it says "Source: none" and shows no state. A brief that hides its source looks fresh when it is not, and the reader acts on old facts. The brief stays under 10,000 characters (oldest journal entries go first, and it says how many), because a hook output that is too big pushes out the user's own context. Text from users or logs sits in a marked untrusted data block.

Test: [test_session_brief.py](../tests/runner/test_session_brief.py) (source and age line, "none" case, cap, data block) and the scenario `manual-session` (hub up, hub stopped with a mirror 7 min old, neither). Mutation: ignoring the mirror FAILS.

## Ask for a permission only after a tap, and badge only what was asked (#1730)
iOS lets a Home Screen app ask for notification permission only from a user action, and a prompt on load is refused or dismissed by habit. The app shows a button ("Alert me when a deadline arrives") and calls `Notification.requestPermission()` only inside its click handler. The app badge counts only the events the user asked for (a deadline arrived, or its task is ready early); opening the app clears it. Nothing else may set it (decision 0150).

Test: [test_deadline_push.py](../modules/comms-app/tests/test_deadline_push.py) checks that `requestPermission` appears only after the click listener in push.js, that the push service worker sets the badge, and that a pain-signal file alone sends no push.


## A new message never moves a reader who scrolled up (#3415)
In a chat, a new message keeps the reader's place when they have scrolled up (more than 40 px from the end). A round jump-to-bottom button (44 px or more) appears at the bottom right, just above the reply box, with a badge at its top left that counts the new messages since the reader scrolled up. A tap scrolls to the end and hides the button and the badge, so does scrolling there by hand. A reader at the bottom still follows new messages with no button. A jump to the end under a reader who is reading old messages loses their place; the button gives them the choice (same idea as Signal and WhatsApp).

Test: [test_chat_jump_button.py](../modules/comms-app/tests/test_chat_jump_button.py): text checks in the pre-push run, and a 375 px browser run in take-screenshots.sh (button without badge when scrolled up, scrollTop unchanged, badge 1 then 2 at the top left, tap scrolls and hides, auto-scroll at the bottom, size >= 44). Mutation: `run-mutation` putting `B.scrollTop=B.scrollHeight` in place of `B.scrollTop=st` FAILS.

## A step that needs the user announces itself before the run (#3448)
When a run will stop and wait for something only the user has (a code from their phone, a key, a tap), the ask that starts the run says so first, with the step number, so the user has it ready instead of finding out mid-run. The gsu ask for a plan with a `$ gsu-totp` line carries a "USER ACTION REQUIRED" line naming that gsu step and the claude-approve entry of the Authenticator app; a plan without one carries no such line.

Test: [test_approval_queue_totp.sh](../tests/test_approval_queue_totp.sh) cases 6-9 (line present with the step number gsu shows, 38 columns, absent with no gsu-totp, step counted after another card). Mutation: `run-mutation` dropping the "USER ACTION REQUIRED:" line FAILS case 6.

## One small box per open question, never a tall banner (#3733)
Open receptionist questions and tasks show as a row of small boxes along the top of the chat. The row is at most 20% of the screen height (390x844), scrolls sideways inside itself, and takes no space when there are none, so reading room is never lost. A box goes away when L4 answers. Tapping a box shows the ask, the last activity time and what or who it waits on; it closes by an x (44 px target) at top right, a tap outside, or a swipe down.

Test: [test_sticky_notes.py](../modules/comms-app/tests/test_sticky_notes.py): 2 notes give 2 boxes in order, an answer removes its box, the CSS keeps `max-height:20dvh` and a hidden empty row, the three ways to close are wired. Mutation: `run-mutation` dropping the done filter FAILS the box-gone case.

## Comment on text with the phone's own select (#1616)
<!-- Index: UX principle: comment on selected text with native select -->

Use the browser's native selection (`selectionchange`) and show one floating "Comment" button (44 px) while text is selected; add a double tap that selects the block. Do not build custom handles: they fight the OS menu. Keep `touch-action: manipulation` on the text so a double tap does not zoom. Store the anchor as the selected text (W3C TextQuoteSelector, [spec](https://www.w3.org/TR/annotation-model/#text-quote-selector)), not a line number: it survives edits elsewhere on the page, and a quote that no longer matches is listed, never dropped. Test: select text, tap Comment, send, reload: the quote is highlighted; edit the quote: it moves to "Comments on changed text". Real-phone check (iOS Safari, Android Chrome) still open: see the PR for #1616.

## Say public or private on every wiki page, in words, in a bar that stays (#2881)
<!-- Index: UX principle: wiki pages always show PUBLIC or PRIVATE -->

Every wiki page carries one fixed top bar: the "Claude todo" header (a link back to the app, so navigation never scrolls away), a banner with the word PUBLIC or PRIVATE plus a sentence, and a light/dark button. The banner differs in word, border style and colour, so colour is never the only signal. The rule is the renderer's own: a page from the `--private` folder is PRIVATE, every other page PUBLIC; the search page says PUBLIC + PRIVATE and marks private hits. Header and banner sit in one fixed box and the page is padded by its height, so they cannot overlap. Light/dark follows `prefers-color-scheme` until the user taps the button; the choice is kept in localStorage.

Test: [test_render_wiki_as_html.sh](../modules/wiki-viewer/tests/test_render_wiki_as_html.sh) cases 20-23. Mutation: `run-mutation` making every page public FAILS case 20; dropping the localStorage write FAILS case 23.

## One word for one thing: say "assign", never "pin", for a worker on a card (#3950)
<!-- Index: UX principle: one word for one thing (assign, not pin) -->

The user sees a word in the app, then the same word in a file name, a log line, a label, a function and a wiki page; when two words mean one thing, or one word means two things ("pin" was both a worker kept on a card and a card kept on top), they cannot tell what a message is about. A worker kept on a card is "assigned" everywhere (button, bar, log, label `assign-of-N`, state dir `ASSIGN`, tool `assign-worker`). "Pin" keeps its other two meanings only: a hash pin (steps files, gsu-file) and the app's card pin (api/pin, #145). A word that changes names a migration, so the old name is read until a one-time step moved the data, then removed.

Test: [test_no_retired_assign_words.sh](../tests/test_no_retired_assign_words.sh) fails when a retired worker-pin word is in a tracked file outside the allow list (lessons, plans, decisions, the migration files, lines marked `retired-ok`); [test_migrate_assign_names.sh](../tests/test_migrate_assign_names.sh) checks the old names still read and move. Mutation: planting `pin-of-` in a new file FAILS the lint.

## In the details view only the conversation scrolls (#3993)
<!-- Index: UX principle: details view scrolls only the chat, buttons stay pinned -->

The card details sheet is a flex column: header, then the conversation (`#scr`, `min-height:0; overflow-y:auto`), then the answer buttons and the text box (`flex:none`). The sheet and the page do not scroll, so the scroll bar ends where the buttons begin and never runs beside them (a bar next to buttons is hard to tap and looks like it belongs to them). Gotcha: a flex child needs `min-height:0` or it grows to its content and the parent scrolls instead.

Test: [test_details_scroll_pinned.py](../modules/comms-app/tests/test_details_scroll_pinned.py): at 390x844 with 30 comments the scroller's bottom is at or above the button bar's top and the document does not scroll. Mutation: removing `overflow:hidden` from `#box` FAILS it; the old layout fails all three static checks.

## Every update in plain words: outcome first, #N, jargon explained (#4287)
<!-- Index: UX principle: relayed updates and receptionist answers in plain words -->

The user read "Handed to the planner: dl-728e13b5: covered, the janitor delegate holds the restic check and the jsonl log" and said "I don't understand". Every relayed update and every receptionist answer says first what happens next for the user, names a card as #N (never a bare dl- key), and explains each jargon word (restic, jsonl, RCA, gsu, P0, delegate, planner, worker) once in a few words. A short Haiku rewrite does it (a word list cannot explain a new word); the raw note is the fallback, so a failed rewrite never hides news.

Test: [test_relay_line.py](../modules/comms-app/tests/test_relay_line.py) (rewrite keeps no dl- key, falls back to the raw note on error, empty, non-ASCII or a leftover key). Mutation: dropping the dl- key check FAILS "fallback: key kept".

## An overlay never scrolls the page behind it (#4521)
<!-- Index: UX principle: an open overlay locks the page behind it -->

The user swiped at the end of the chat and, after closing it, found the case list scrolled halfway down. Every overlay (detail sheet, settings, new issue, chat panel) now locks the page through one shared `lockPage(key)` / `unlockPage(key)` pair. The page is fixed while any overlay holds a key, so closing chat that was opened over the detail sheet keeps the page locked and the scroll position; the last close restores it. The chat panel also has `overscroll-behavior:contain` as a second guard ([MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/overscroll-behavior)). A new overlay must call the pair, not set the lock class by hand.

Test: [test_overlay_locks_page.py](../modules/comms-app/tests/test_overlay_locks_page.py) (mutation: dropping the chat lock call FAILED).

## One alarm, one bounded card (#4494)
<!-- Index: UX principle: each alarm is its own bordered card with a short title -->

The user said of the alarm list "I can't really tell where one ends and the next begins". Every alarm is its own bordered element with a gap, a title of at most 38 characters, the owner on line 2, details behind a tap, and a short link ("PR 3832", never a full URL). Repeats fold into one card with a count. Severity shows by a left border and a number, never by colour alone. The Stop all and P0 buttons sit outside the list and never cover it. Plan: [alarms-panel-phone](plans/alarms-panel-phone.md).

Test: planned in build card 3 of the plan (browser test at 390x844: boxes do not overlap, gap at least 6 px, buttons visible; mutation: removing the gap must FAIL).

## A group that does different work gets its own band, split by a thin divider (#4499)
<!-- Index: UX principle: a different kind of work gets its own band in a shared list -->

In the Now section the manager's cards (worker or Agent is the manager, or the manager label) are listed first, then one thin divider line, then the worker cards. Why: the two groups need different things from the user, and mixed together the manager's cards got lost between worker cards. Each group keeps its order. With no manager cards or no worker cards there is no divider (a divider with nothing on one side is noise). Screenshot at 390x844: [4499-now-band-0.png](shots/4499-now-band-0.png).

Test: [test_now_manager_band.py](../modules/comms-app/tests/test_now_manager_band.py) (both groups: manager first and one divider; only workers; only manager). Mutation: always drawing the divider FAILS it (CAUGHT).

## The details view shows what the worker on the card is doing (#4540)
<!-- Index: UX principle: card details show the holding worker's live status block -->

The user asked "when I'm viewing issue details I want to know if a worker is actively working on the card and what they're doing ... same format as the main page" (#4159). `/api/issue/N` carries `block`: the busy status block of the worker whose task line starts with `#N` (`card_block`, null when none holds it). The page draws it with the one builder `cblock` that the main page uses, above the conversation, with the worker's color; read-only (no stop or wake buttons). No second renderer.

Test: test_serve_comms_app.sh IB1 (held card -> block equal to the one in /api/status; free card -> none) and IB2 (details view calls `cblock`); browser shot `3-thread-worker-block`. Mutation: dropping `block` from the reply FAILED IB1.

## Card text keeps room: at least 8 lines on a phone (#4860)
<!-- Index: UX principle: card details keep 8 lines of text next to title, buttons and send box -->

The user said "when title is long or buttons are present, text gets lost". The title, answer buttons and send box each had a cap of 30-45% of the screen, so the text area got 0 px. Now: the title clamps to 2 lines (1 on screens under 700 px tall) and a tap opens it; answer buttons cap at 22vh (14vh under 700 px, two columns, they scroll); the send box caps at 35vh. Rule: the caps of everything around the text must leave it at least 8 lines at 375x667. Considered, not built: hide the header on scroll (the header holds the close button), a bottom sheet for answers (a second layer to learn). Community opinion was not checked (no Reddit access; asked via broker). Apple HIG (Layout, Toolbars) and Material 3 (Top app bar) were fetched on 2027-01-01 (#4875) but render only by JavaScript, so no text came back; Stack Overflow was not searched. The rule rests on the 8-line test, not on those guides. The summarize test now expects the title clamped to exactly 2 lines: an intended change (it used to wrap to 5+), not a looser check. Clamp docs: [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/-webkit-line-clamp).

Test: [test_details_text_room.py](../modules/comms-app/tests/test_details_text_room.py) (375x667 and 390x844, longest title, 4 buttons). Mutation: removing the clamp FAILS it; turning the short-screen rules off FAILS "at least 8 lines" (CAUGHT).

## Questions for the user live in one place (#5117)
<!-- Index: UX principle: every question that needs the user is on the Open asks page -->

The user said "centralize where all questions needing me are asked". Every open ask is one block on `/open-asks` (linked as "asks" under the list header and in Settings): card and title, who needs what and how long ago, the question in plain words, one button per option (44 px tall), and a "Chat with manager" link. A tap sends the answer as a comment on that card and the block goes away at once; with none left the page says "Nothing needs you right now." Oldest first, at most 15. Details: [decision 0361](decisions/0361-one-open-asks-page.md).

Screenshot at 390 px: [with an ask](shots/5117-open-asks.png) (1 ask). The after-answer and empty shots are not linked: the two files are the same image, to be re-shot with 3 asks (take-screenshots.py seeds them).

Test: [test_open_asks_route.py](../modules/comms-app/tests/test_open_asks_route.py) (3 asks listed, a test prompt and a status note not, one comment on the right card, 0 asks empty) and the 390 px browser walk in take-screenshots.py (no sideways scroll, 44 px targets, block gone after a tap, empty state).

## An agent's own errors go back to that agent, not the user (#5121)
<!-- Index: UX principle: a server refusal of an agent's action goes back to the agent, never shown raw -->

The user saw "I did not change item 11443: the EDIT had no new text." and said "We should change that system so you see that note not me". Rule: when the server refuses an action an agent wrote (the receptionist's EDIT, CANCEL, REMIND), it tells the agent, which gets one retry in the same turn. The user sees only the final result, or one plain sentence if the retry is refused too; the raw server line goes only to the chat log (`refused` field). Same-turn, at most 1 retry (manager decision): a next-turn note would leave the request undone until the user writes again. RCA: [0260](rca/0260-receptionist-refusal-shown-to-user.md).

Screenshot at 390 px (a refused EDIT): [5121-refused-edit-390.png](shots/5121-refused-edit-390.png), taken by [shot_refusal_retry.py](../modules/comms-app/tests/shot_refusal_retry.py). Server test: [test_refusal_retry_server.py](../modules/comms-app/tests/test_refusal_retry_server.py).

Test: [test_refusal_retry.py](../modules/comms-app/tests/test_refusal_retry.py) (empty EDIT retried and fixed; refused twice -> one sentence; success unchanged, no retry; REMIND refusal). Mutation: treating no line as refused FAILS it (CAUGHT).
