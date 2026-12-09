import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/notifications/notification_service.dart';
import 'core/performance/frame_probe.dart';
import 'widgets/common/premium_error_widget.dart';
import 'core/profiles/internal_profile_app.dart';

const internalIndependentProfiles = !kReleaseMode &&
    bool.fromEnvironment('INTERNAL_INDEPENDENT_PROFILES', defaultValue: false);

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    debugPrint('[MoneyManagerStartup] flutter_binding_ready');
    FrameProbe.install();

    // Catch Flutter framework errors
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint(
          '[FlutterError] Caught framework error: ${details.exceptionAsString()}');
    };

    // Override the default ErrorWidget builder to present our premium diagnostic error widget
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return PremiumErrorWidget(details: details);
    };

    // Catch platform level asynchronous errors
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      debugPrint(
          '[PlatformDispatcherError] Caught async error: $error\n$stack');
      return true; // Mark as handled
    };

    runApp(const ProviderScope(
      child: internalIndependentProfiles
          ? InternalProfileApp()
          : MoneyManagerApp(),
    ));
    debugPrint('[MoneyManagerStartup] run_app_returned');
    var firstFrameObserved = false;
    WidgetsBinding.instance.addTimingsCallback((timings) {
      if (!firstFrameObserved && timings.isNotEmpty) {
        firstFrameObserved = true;
        debugPrint('[MoneyManagerStartup] first_frame_rasterized');
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      debugPrint('[MoneyManagerStartup] first_framework_frame');
      if (internalIndependentProfiles) return;
      final notifications = NotificationService.instance;
      await notifications.initialize();
      await Future.wait([
        notifications.scheduleWeeklyBackupReminder(),
        notifications.scheduleMonthEndBudgetReminder(),
      ]);
    });
  }, (error, stackTrace) {
    debugPrint('[ZoneError] Unhandled asynchronous error: $error\n$stackTrace');
  });
}
