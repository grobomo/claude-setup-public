# Lesson: a back-off that counts every start cannot tell a planned handoff from a crash loop (#1411)
Topics: deploy-and-services shell-and-scripts

On 2026-12-18 three clean handoff restarts in an hour made the fourth hit "3 starts in 3600s", so no manager ran for 20 minutes. Boot, resume and hand starts were already tagged and uncounted; handoff restarts were not. Fix: the restarting script leaves a marker, the start script tags and consumes it, and handoff starts get their own higher cap. A marker older than 10 minutes is ignored so a leftover file cannot hide a real crash.

Check: when a safety limit counts events, list every planned way the event can happen and tag each one.
