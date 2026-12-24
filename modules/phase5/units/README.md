# modules/phase5/units: retired (#2641)
<!-- Index: phase5 units README || retired: the phase 5 timers are clock jobs now -->

The five phase 5 user timers and services that lived here are gone (#2641, part of #1728). They run as clock jobs in [../../clock/user-jobs-fast.d](../../clock/user-jobs-fast.d/README.md) (`phase5-*`), started by `../start-clock-job`. The continuous-work installer disables any old copy (retired-units.d). The parent README is ../README.md.
