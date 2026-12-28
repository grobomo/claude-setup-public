# Lesson: an allow-list regex needs fullmatch and escaped fill values, not search (#3671)
Topics: security

The console runner page lock used re.search, so /x?u=ALLOWED passed; the filled base (dots) and server id went into the patterns unescaped. Use fullmatch and re.escape the values, but only in patterns (server_url stays plain). Test: an open of base + /x?u= + allowed URL must stop; mutate fullmatch back to search.
