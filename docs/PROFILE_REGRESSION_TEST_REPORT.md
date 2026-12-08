# Gate 1C-C regression tests

Synthetic foundation tests cover overlapping IDs, lease revocation, concurrent writes, stale provider results, PIN lockout/rekey, switch authentication and idle UI lock. The repository Flutter suite covers accepted category, Money Map, billing, transaction and diagnostic regressions. The Node snapshot suite checks three host/guest isolation cases. See the implementation report for final command results.

The full local Flutter suite passed 217 tests, and CI run `48052210401` passed Flutter and all three Node snapshot tests. The golden assertion is unchanged. New isolation cases are synthetic; no historical migration or physical Android UAT was performed.
