#!/usr/bin/env python3
"""test_sticky_ubar.py: icon row sticks; alarm on Stop all row (#641).

No node here, so the page CSS and JS are checked as text.
Run: python3 -I test_sticky_ubar.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def rule(sel):
    """Body of the CSS rule for exactly this selector ('' if none)."""
    m = re.search(r'(?:^|\})' + re.escape(sel) + r'\{([^}]*)\}', src,
                  re.M)
    return m.group(1) if m else ""


U = rule("body.list #ubar")
check("#ubar is position:sticky", "position:sticky" in U)
check("#ubar sits under header+links+usage+search bar",
      "top:calc(var(--hh,2.6em) + var(--lh,0px) + var(--uh,0px)"
      " + var(--sh,0px))" in U)
check("#ubar is opaque, above the list (z-index, background)",
      "z-index:4" in U and "background:var(--bg)" in U)
check("search bar hidden (shide): #ubar moves up, no gap",
      rule("body.list.shide:not(.sup) #ubar")
      == "top:calc(var(--hh,2.6em) + var(--lh,0px) + var(--uh,0px))")
check("search bar height is re-measured on resize",
      "if(sb)ro.observe(sb)" in src)

i = src.index("function stopbar(")
sb = src[i:src.index("\n// #313", i)]
check("alarm chip goes in before the Stop all button",
      sb.index("if(ac)b.appendChild(ac)") < sb.index("b.appendChild(k)"))
i = src.index('var CSK="";function cstat(')
cs = src[i:src.index("function cfold(", i)]
check("cstat hands the chip to the Stop all row",
      "var ac=A&&alarmchip(A);if(T)stopbar(SS,d.stop,ac)" in cs)
check("chip shows without a token too (own #stopbar)",
      'else if(ac){var ab=el("div","","");ab.id="stopbar";'
      'ab.appendChild(ac);SS.appendChild(ab)}' in cs)
check("#cstat no longer holds the alarm line",
      '"cb alarm"' not in cs and "S.appendChild(ac)" not in cs
      and "#cstat .alarm" not in src)
i = src.index("function alarmchip(")
ch = src[i:src.index("return ac}", i)]
check("chip keeps 'Alarm: ' lines and the on state",
      '"Alarm: ")+x' in ch and '" on"' in ch)
check("chip taps fold/unfold, keyboard too",
      'ac.classList.toggle("open")' in ch and 'e.key=="Enter"' in ch)
check("chip on = bold", rule("#stopbar .alarm.on")
      == "color:var(--fg);font-weight:bold")
A = rule("#stopbar .alarm")
check("chip has room (10em, so Stop all and P0 stay on one row at 375 px: #975) but may shrink (#680)",
      "min-width:0" in A and "flex:1 1 10em" in A)
check("bar wraps; paused: chip takes the full row (#680)",
      "flex-wrap:wrap" in rule("#stopbar")
      and rule("#stopbar.on .alarm") == "flex-basis:100%")
check("open chip never breaks inside a word (#680)",
      "overflow-wrap:break-word" in rule("#stopbar .alarm.open .cr")
      and "anywhere" not in A + rule("#stopbar .alarm.open .cr")
      and "break-all" not in src.split("#stopbar .alarm")[1][:400])
check("folded chip lines cut with ...", "text-overflow:ellipsis"
      in rule("#stopbar .alarm .cr"))
check("buttons stay right", rule("#stopbar>button:first-of-type")
      == "margin-left:auto")
check("locked body: title top 0, not the bar height (#844)",
      "body.lock.list.hasap h1{top:0}" in src)
print("failed", fails)
sys.exit(1 if fails else 0)
