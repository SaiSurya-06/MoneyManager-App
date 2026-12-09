import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'profile_foundation.dart';
import 'profile_internal_test_shell.dart';
import 'profile_pin_authenticator.dart';

/// Constructed only by the explicitly flagged ARM64 profile build.
class InternalProfileApp extends StatefulWidget {
  const InternalProfileApp({super.key, this.clock, this.root});

  /// Allows the internal Android test to advance idle time deterministically.
  final ProfileClock? clock;

  /// Test-only override for the profile data root.
  final String? root;

  @override
  State<InternalProfileApp> createState() => _InternalProfileAppState();
}

class _InternalProfileAppState extends State<InternalProfileApp> {
  late final Future<_InternalServices> _services = _createServices();

  Future<_InternalServices> _createServices() async {
    final support = await getApplicationSupportDirectory();
    // Android's distinct application ID gives this directory a different
    // sandbox from the installed production application.
    final root = widget.root ??
        p.join(support.path, 'independent-profile-internal-v1');
    debugPrint('[ProfileAuth] root=$root');
    final registry = ProfileRegistry(root);
    final pins = UuidProfilePinAuthenticator(
        registry, SecureProfileSecretStore(const FlutterSecureStorage()));
    final session = ProfileSession(registry, pins,
        DeviceProfileBiometricAuthenticator(LocalAuthentication()),
        clock: widget.clock);
    return _InternalServices(registry, session,
        ProfileDatabaseManager(root, registry, session), pins);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_InternalServices>(
        future: _services,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const MaterialApp(
                home: Scaffold(
                    body: Center(
                        child: Text(
                            'Unable to open internal profiles. Please restart the test app.'))));
          }
          if (!snapshot.hasData) {
            return const MaterialApp(
                home:
                    Scaffold(body: Center(child: CircularProgressIndicator())));
          }
          final services = snapshot.data!;
          return ProfileInternalTestShell(
            registry: services.registry,
            session: services.session,
            manager: services.manager,
            uuidPins: services.pins,
          );
        },
      );
}

class _InternalServices {
  final ProfileRegistry registry;
  final ProfileSession session;
  final ProfileDatabaseManager manager;
  final UuidProfilePinAuthenticator pins;

  _InternalServices(this.registry, this.session, this.manager, this.pins);
}
