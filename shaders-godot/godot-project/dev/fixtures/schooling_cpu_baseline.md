# CPU schooling reference

`schooling_cpu_baseline.json` records the implementation before the 2026-10-09
cached worst-neighbor selector and local packed-input optimization. The fixture
includes mixed species, metric and topological swimming, partner preference,
coincident positions, vertical bands and zero headings, at 16/64/128/256 fish.
Each row contains separation/alignment/cohesion vectors (9 components), neighbor
count, school speed in millimeters and seven ordered topological neighbor slots.

`smoke_schooling_force_equivalence.gd` compares forces, counts, speed and the set
of neighbours, and independently exercises ties and float32 distance rounding.
Slot order is not compared: every reader treats the slots as a set.

The recorded implementation could count one neighbour twice in groups of 64 or
fewer, because its small-group fallback re-added fish the grid had already found.
v0.2.56 fixed that. The recording is unchanged; its 40 affected rows (9 at 16
fish, 31 at 64) are checked against a brute-force reference in the smoke instead.
Every other row is checked against both.
This is a behavior-preservation fixture: do not regenerate it to bless a failing
performance change. Deliberate future behavior changes need reviewed expectations.
