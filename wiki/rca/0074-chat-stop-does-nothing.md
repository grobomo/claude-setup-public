# RCA 0074: the chat Stop x did nothing live
<!-- Index: RCA 0074: chat Stop x does nothing || Stop only worked while the model process lived; 409s were hidden (#4212, #1728) -->

## Symptom
On 2026-12-29 the user tapped Stop twice and nothing happened. The journal showed 19 POST /api/chat/cancel calls, all 409 "nothing running", each 4-8 s into a running turn (card #4212).

## 5 whys
1. Why 409? chat_cancel() (#3728) answered "running" only while CHAT_PROC["p"] held a live process. A turn holds CHAT_LOCK much longer than that.
2. Why was there no live process? Three windows had none: the pre-work before chat_run (refresh_reception, session restore, picture copies), the whole link turn (web_turn used subprocess.run, so it never set CHAT_PROC["p"] at all), and any moment after p.poll() saw the process exit (a wrapper in SCOPE_CMD that exits early would look like that). Which window the live taps hit is not proven; the fix covers all three.
3. Why did the user see nothing? The cstop handler ended in `.catch(function(){})` and never read the answer, so every 409 was silent.
4. Why did #3728's tests pass? Its fake claude starts at once and sleeps, and the test taps Stop only after the fake process is alive: the one window that worked. No test tapped during pre-work or a link turn, and no test looked at what the page shows for a refused Stop.
5. Why did nothing catch it? "Turn is running" was modelled as "process is alive" instead of "CHAT_LOCK is held", and a swallowed error removed the only visible signal.

## Fix (#4212)
- CHAT_PROC["busy"] is true from CHAT_LOCK acquire to release; chat_cancel() answers 200 whenever busy, sets the cancel flag and kills a live process if any.
- chat_check() raises ChatCancelled between steps: before and after the link fetch, inside chat_run before the model starts (under CHAT_PROC_LOCK, so no race), and before anything is logged or routed. One handler in chat() returns {"cancelled": true}.
- web_turn uses chat_run, so Stop kills its model call too.
- The page shows "stopping..." and then the server's refusal ("stop: nothing running").
- tests/test_chat_stop_phases.sh taps Stop in each phase and when idle; run-mutation without the pre-work check fails it.

## Open
If SCOPE_CMD's wrapper exits while the model keeps running, Stop now answers 200 and the turn returns cancelled, but chat_kill only reaches the wrapper's process group. Not seen in tests; check the journal after the next live Stop.
