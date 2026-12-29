# Lesson: to scroll only part of a sheet, make it a flex column and give the scroller min-height:0 (#3993)
Topics: comms-app

Why: when the whole sheet scrolls (overflow on the parent), its scroll bar runs down beside the pinned buttons. Fix: parent `display:flex;flex-direction:column;overflow:hidden`; the one part that should scroll gets `flex:1 1 auto;min-height:0;overflow-y:auto`; buttons are `flex:none`. Without `min-height:0` the child will not shrink below its content and the parent overflows again. Scroll code (`scrollTop`, `scrollHeight`) must point at the new scroller, not the old parent: grep every use.
