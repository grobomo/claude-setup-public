# Lesson: a check over "every X" must find X itself, not read a hand list (#5213)
Topics: testing

The machine-poster voice test listed 3 files by hand; a 4th poster came later and looped on gate refusals for days. Now the test derives the set (tools named in modules/clock/*.d that call say) and keeps an allow file with a reason per exception, plus a floor on the count so a broken discovery fails loudly.
