# Lesson: swallow only the TypeError of a dropped network, rethrow the rest (#679)

fetch() rejects only on a network failure, as a TypeError (Safari text: "Load failed"); an HTTP 500 resolves normally (MDN: https://developer.mozilla.org/en-US/docs/Web/API/Window/fetch). A fetch chain with no catch turns each phone sleep or VPN reconnect into an unhandledrejection and a manager alert. A blanket `.catch(function(){})` fixes the noise but hides real bugs (bad JSON is a SyntaxError, an HTTP error is a thrown status). So use one helper: `if(!(e instanceof TypeError))throw e;` then show the existing retry hint. Also check `r.ok` before `r.json()` so an HTTP error is reported with its status.

Check: grep every `fetch(` in the page JS and confirm a catch follows (tests/test_fetch_network_drop.py does it). No browser here: add a Playwright run with the route aborted once to CI.
