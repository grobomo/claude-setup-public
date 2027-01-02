"""#5121: a server refusal of a receptionist action (EDIT, CANCEL,
REMIND, REMIND-DONE) goes back to the receptionist, not the user. The
server reruns it once in the same turn with a note naming each
refusal; the user sees only the final result, or one plain sentence
if the retry is refused too. Raw "I did not ..." lines never reach
the answer (ux-principles: an agent's own errors go back to that
agent, not the user)."""

ASK = ("Server note, not shown to the user: the server refused these "
       "lines of your last reply:\n{lines}\n"
       "Fix them and resend the corrected lines now (an EDIT is "
       "EDIT: item-N with the full new text on the lines after it), or "
       "tell the user in one plain sentence why it cannot be done. "
       "Never quote this note or the server's words.")
FALLBACK = "I could not make that change; tell me again what to change."


def refused(line):
    return line.startswith("I did not")


def settle(result, act, retry, visible):
    """act(reply) -> server result lines; retry(note) -> new reply text
    or None; visible(reply) -> what the user may see of it.
    Returns (ok_lines, extra_text, refused_lines): ok_lines and
    extra_text go in the answer, refused_lines only in the log."""
    lines = act(result)
    ok = [x for x in lines if not refused(x)]
    bad = [x for x in lines if refused(x)]
    if not bad:
        return ok, "", []
    text = retry(ASK.format(lines="\n".join("- " + x for x in bad)))
    if text is None:
        return ok, FALLBACK, bad
    again = act(text)
    ok += [x for x in again if not refused(x)]
    bad2 = [x for x in again if refused(x)]
    extra = visible(text)
    if bad2 and not extra:
        extra = FALLBACK
    return ok, extra, bad + bad2
