"""#4245: both receptionist answer calls use RECEPTION_MODEL (sonnet);
the two summary calls stay on haiku."""
import re, sys
src = open("modules/comms-app/serve-comms-app.py").read()
errs = []
if not re.search(r'^RECEPTION_MODEL = "sonnet"$', src, re.M):
    errs.append("RECEPTION_MODEL is not sonnet")
uses = re.findall(r'"--model", (RECEPTION_MODEL|"haiku")', src)
if uses.count("RECEPTION_MODEL") != 2:
    errs.append("want 2 RECEPTION_MODEL calls, got %d" % uses.count("RECEPTION_MODEL"))
if uses.count('"haiku"') != 2:
    errs.append("want 2 haiku summary calls, got %d" % uses.count('"haiku"'))
if uses[:2] != ["RECEPTION_MODEL"] * 2:
    errs.append("first two calls (link, chat) must use RECEPTION_MODEL")
print("\n".join(errs) or "ok")
sys.exit(1 if errs else 0)
