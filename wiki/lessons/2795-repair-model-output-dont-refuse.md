# Lesson: when a model's output breaks a cosmetic limit, repair it (cut, drop, escape) and keep the result; refuse only what cannot be made safe (#2795)
Topics: review

Most refused auto-reviews came from one fix over 400 characters: one long line threw away a whole useful review. A length cap, a blank entry or an `@` can be fixed by the tool without changing meaning much (cut with `...`, drop, write `(at)`), and the output says what was changed. Wrong types, URLs outside the repo and secret shapes stay refusals: those cannot be repaired safely. A schema `maxLength` helps but is not a guarantee, so the code cut stays.
