# RCA: a delegate key that asks for several cards is marked built after the first card (#5212)
<!-- Index: RCA: multi-card delegate key dropped after first card || fixed in #5212, part of #1728 -->
Topics: workers

Found: 2027-01-02, delegate dl-a717ee7b (draft dl-fd971fa0). Part of #1728.

## Symptom
dl-e592e737 asked for three cards (part 2 first, top of the P0). Only parts 3 and 4 were filed (#4325, #4326). built-keys.txt got "dl-e592e737 title", so the key left every later feed; no flip card existed 6 h later.

## 5 whys
1. Why did part 2 never get a card? The feed dropped the key once a card title named it.
2. Why drop on one title? collect-planner-feeds (#4113) treats any card title naming the key as "built", forever.
3. Why does one key name three cards? The manager put three cards in one TEXT; the key scheme is one key = one card.
4. Why was that allowed? tools/delegate checks the spec shape, never how many cards the TEXT asks for.
5. Why did nothing catch it? No check reads a delegate against the board.

## Options
Reddit: not asked (internal state). A: tools/delegate refuses a TEXT asking for several cards (chosen, decision 0358). B: the feed keeps a key until each named part has a card (needs parsing free text for parts; fragile). C: a sensor counting delegates with an unmet Done-when (detects, does not prevent).

## Fix
tools/delegate exits 2 on "three cards" / "cards for parts"; --several-cards overrides. Test: tests/test_delegate_several_cards.sh. Mutant: the check returns False; 3 cases fail.
Proof signal: 7 days with no delegate whose named parts lack a card.

## System that prevents it
Enforced by: tests/test_delegate_several_cards.sh
Proof signal: 7 days with no delegate whose named parts lack a card
Check: bash tests/test_delegate_several_cards.sh
