# Lesson: give an isolated turn its own log identity, or later hand-overs pull it in (#1124)

A web-derived chat turn is logged with sid "" and web:true. route_chat and chat_history select rows by session id, so an empty sid keeps untrusted-derived text out of every thread hand-over without touching those functions. Test it by mutating the sid and watching a test fail.
