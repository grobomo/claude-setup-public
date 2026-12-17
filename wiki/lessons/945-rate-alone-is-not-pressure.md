# Lesson: a rate gate needs a harm signal beside it (#945)

Swap-in pages/min tripped on 66% of samples while 1 GB+ was free: activity is not harm. Gate on activity AND a stall measure (PSI), and make a missing harm number fail to the old safe rule. When a log from before the change lacks the new number, replay from the nearest other row and keep the hold if there is none, so the what-if stays an upper bound.
