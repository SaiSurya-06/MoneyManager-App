import 'dart:developer' as developer;
import 'dart:ui' show FrameTiming;
import 'package:flutter/widgets.dart';

/// Opt in with --dart-define=PERF_TRACE=true on a profile build. Emits only
/// aggregate frame durations; it never records financial or screen content.
class FrameProbe {
  FrameProbe._();

  static const enabled = bool.fromEnvironment('PERF_TRACE');
  static final _build = <int>[];
  static final _raster = <int>[];

  static void install() {
    if (!enabled) return;
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
  }

  static void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      _build.add(timing.buildDuration.inMicroseconds);
      _raster.add(timing.rasterDuration.inMicroseconds);
    }
    if (_build.length < 120) return;
    _build.sort();
    _raster.sort();
    int percentile(List<int> values, double p) =>
        values[(p * (values.length - 1)).round()];
    developer.log(
      'frames=${_build.length} build_us_p50=${percentile(_build, 0.50)} '
      'build_us_p95=${percentile(_build, 0.95)} '
      'build_us_p99=${percentile(_build, 0.99)} '
      'raster_us_p50=${percentile(_raster, 0.50)} '
      'raster_us_p95=${percentile(_raster, 0.95)} '
      'raster_us_p99=${percentile(_raster, 0.99)}',
      name: 'MoneyManager.FrameProbe',
    );
    _build.clear();
    _raster.clear();
  }
}
