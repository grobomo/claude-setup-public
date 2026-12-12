# UX principles for apps I build

Like [lessons.md](lessons.md), but for app and web design. Read it before building or changing any user interface (the comms app, artifact pages, anything with buttons). Each principle names the issue it came from and how to test it.

## Every tap shows feedback within 100 ms (#145)

A tap that changes nothing on screen for a second looks like a missed tap, so people tap again. Show the result at once ("optimistic UI"), then confirm with the server; undo the change and show an error if the server says no. While waiting, mark the control as busy (a pulse or a spinner). Skip the optimistic step for destructive or irreversible actions: show "working..." instead.

Why 100 ms: the long-standing limit for a response to feel instant ([Nielsen via InformIT](https://www.informit.com/articles/article.aspx?p=1272554); [O'Reilly, High Performance Mobile Web, ch. 8](https://www.oreilly.com/library/view/high-performance-mobile/9781491912546/ch08.html); [Simon Hearne, optimistic UI](https://simonhearne.com/2021/optimistic-ui-patterns)).

Community opinion (Reddit, not official docs): move the toggle to its new state first, then show the pending cue; a pending look close to the final look makes a failed save less jarring; tell screen readers the state too, e.g. `aria-pressed` ([r/webdev](https://reddit.com/r/webdev/comments/1lae6ql/toggle_switch_with_intermediate_loading_state/)).

Test: in the browser test, hold the server response (Playwright `page.route` that does not answer yet) and check that the control changed anyway; then answer with an error and check it is undone. Example: the pin check in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

## Respect "reduce motion" (#133)

Every animation gets an off switch under `@media (prefers-reduced-motion:reduce)`. The feedback must still show without motion (a state or color change, not only a pulse).

Test: emulate `reduced_motion="reduce"` and check `animationName` is `none`.

## Phone first

The user reads on a phone. Tap targets at least 44 px ([Apple HIG](https://developer.apple.com/design/tips)); no hover-only controls; nothing that needs a desktop.

## Text boxes grow with the text (#179)

A fixed two-line box hides most of a long reply, so editing means scrolling inside a tiny window. Let the box grow with its content up to a cap (40% of the screen), then scroll inside it; shrink it again when it is emptied. Measure only when visible: a hidden box reports height 0.

Test: type 30 lines, check the height grew and stayed under the cap; clear, check it shrank.

## The app title goes home (#208)

Tapping the app's name at the top takes you to the main list from any view, closing whatever is open on top of it. People expect this from websites, where the logo or site name links to the home page ("Website Logos Should Link to the Homepage", [Nielsen Norman Group, Homepage Links Remain a Necessity](https://www.nngroup.com/articles/homepage-links/)). The same article warns that not every user knows this convention, so the list keeps its other ways back (the x and Back buttons). If the title still shows above a sheet, a tap there counts too: do not let the backdrop swallow it.

Keep the title visible on full-screen views too (the issue page), so the way home is always on screen. On the list itself, where there is nothing to close, a tap refreshes the list: a tap that does nothing reads as broken (user feedback on #208).

Test: open an issue (follow a link inside it, so the back stack is not empty), tap the title, check the sheet is closed and that the next back does not reopen the old issue. Example: the #208 check in [take-screenshots.py](../modules/comms-app/tests/take-screenshots.py).

## Further reading

- [Nielsen's 10 usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/) -- "visibility of system status" is the first one.
- [UX Project Checklist](https://github.com/orepras/uxchecklist.github.io) (community, open source).
