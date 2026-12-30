# Lesson: two modes that share one visual state need one owner, and a click-through test (#4341)
Topics: testing comms-app

PR 3895 added Assign pick (flag AP) next to P0 pick (flag PICK); both drive one body class (p0pick). Each button only set its own flag, so both could be on, and the Assign bar could stay while P0 pick was on. Fix: starting one mode clears the other and redraws both bars. A grep for the label text does not prove a flow: drive it in the browser (tools/check-comms-app-browser --run FILE DIR runs one test alone, minutes faster than the whole check). Gotcha: the stop bar sits in the folded status panel, so a browser test must open it (#usage) first.
