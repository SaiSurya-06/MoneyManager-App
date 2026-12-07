# Flutter rendering optimization

The ledger already uses `ListView.builder`, so row construction is lazy. The confirmed waste was computing its entire filtered and sorted collection in every parent build; this is now state-keyed. No widget effects or animations were removed. Light/dark themes are unchanged.

`FrameProbe` is disabled by default. A profile build with `--dart-define=PERF_TRACE=true` logs aggregate build/raster P50/P95/P99 microseconds per 120 frames, without transaction values or screen contents. It cannot replace a trace for navigation or touch latency. Repaint boundaries, chart painting, `shrinkWrap`, and reduced-motion behavior should be changed only after device frame traces identify a cost.
