# Lesson: hide a "clear" control with :placeholder-shown in CSS, not a JS input listener, so text set by script counts too (#3796)
Topics: comms-app

The chat box gets text from many places (typing, paste, a failed send giving the question back, a Stop, Chat about this). A JS `input` listener only sees typing; `#q:placeholder-shown~#qclear{display:none}` follows the value whatever set it. It needs a non-empty placeholder.
