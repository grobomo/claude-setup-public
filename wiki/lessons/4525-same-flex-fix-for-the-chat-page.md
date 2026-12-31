# Lesson: a page-level scroll needs the flex fix on body, not just on a sheet (#4525)
Topics: comms-app

Why: #3993 fixed the details sheet, but the chat page scrolled the whole document (sticky footer), so its scroll bar ran beside the send box. Same cure on `body.chat`: flex column, `overflow:hidden`, `height:100dvh`; only `#chatlog` gets `flex:1 1 auto;min-height:0;overflow-y:auto`. When a fix lands in one screen, grep for the sibling screens with the same shape. Test: inject filler into the real element, assert the scroller bottom is above the footer top and the document does not scroll.
