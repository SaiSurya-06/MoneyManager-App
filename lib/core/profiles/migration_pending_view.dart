import 'package:flutter/material.dart';

/// Internal Gate 1C-B holding screen. It never receives a financial provider.
class MigrationPendingView extends StatelessWidget {
  const MigrationPendingView({super.key, required this.profileName, required this.onRecovery});

  final String profileName;
  final VoidCallback onRecovery;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Migration pending')),
        body: SafeArea(
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$profileName’s financial records are awaiting ownership confirmation.'),
              const Text('Your existing records have not been moved.'),
              TextButton(onPressed: onRecovery, child: const Text('Recovery options')),
            ]),
          ),
        ),
      );
}
