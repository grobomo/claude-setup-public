# Lesson: with dateext, an hourly timer needs a unique dateformat (#1088)

The host logrotate.conf has `dateext` (suffix -YYYYMMDD). With `size 200M` and an hourly timer, the 2nd rotation on a day hits "destination ...gz already exists", exits 1, and the log grows uncapped (sudo.log reached 411 MB). Fix: `dateformat -%Y%m%d-%s` (epoch seconds make each name unique).

Gotcha: a test that runs a drop-in file alone does not read the main config, so dateext is off and the bug cannot show. Test through a main config with `dateext` plus `include`.

Check: mutate the format to `-%Y%m%d`; the same-day test must fail.
