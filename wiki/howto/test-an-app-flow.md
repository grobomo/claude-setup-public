# How to: test an app screen the way a user does
<!-- Index: Test an app screen in a real browser || tools/run-app-flow: user steps at 390x844, a screenshot per step (#3854) -->

A grep of the source cannot see a button that is clipped or covered. For a card on an app screen (label `app-screen`, or "app screen" in its title or body), run the user steps in a browser before Verify.

```
tools/run-app-flow FLOW.json URL OUT
```

FLOW.json is a list of steps: `{"do":"open"}`, `{"do":"tap","selector":"#sum"}`, `{"do":"read","selector":"#out","contains":"Summary"}`. Each step saves `OUT/NN-name.png` (390x844). A tap passes only if the control's center is on screen and `document.elementFromPoint` there is the control (or a child); then the mouse clicks that point. First failing step: `FAIL step N NAME: WHY`, exit 1. No browser: exit 3 (SKIP; say so, it is not a pass). Browser: `PW_CDP_URL` or `CHROME`.

Example run with the browser image: see `tests/run_app_flow_cases.py` and the two fixtures in `tests/fixtures/app-flow/` (Summarize clipped in the header: fails at step 3; in view: passes).

Gate: `tools/board verify N --test FILE` refuses an app-screen card whose steps hold a grep and no `run-app-flow` result (exit 2).

Why a grep passed before (#3854): the worker brief offers it as the Live check, `tools/route-start:157`: "`grep -q TEXT FILE`, ... for a router change grep the live file instead".
