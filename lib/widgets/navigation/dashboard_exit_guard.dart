import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

class DashboardExitGuard extends StatefulWidget {
  const DashboardExitGuard({
    super.key,
    required this.atDashboard,
    required this.isAuthenticated,
    required this.child,
  });

  final bool atDashboard;
  final bool Function() isAuthenticated;
  final Widget child;

  @override
  State<DashboardExitGuard> createState() => _DashboardExitGuardState();
}

class _DashboardExitGuardState extends State<DashboardExitGuard> {
  bool _dialogOpen = false;

  Future<void> _confirmExit() async {
    if (_dialogOpen ||
        !widget.atDashboard ||
        !widget.isAuthenticated() ||
        ModalRoute.of(context)?.isCurrent != true ||
        GoRouter.of(context).canPop()) {
      return;
    }
    _dialogOpen = true;
    try {
      final exit = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: const Text('Do you want to exit the app?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('No'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      );
      if (exit == true && mounted && widget.isAuthenticated()) {
        await SystemNavigator.pop();
      }
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = Theme.of(context).platform == TargetPlatform.android;
    final hasPreviousPage = ModalRoute.canPopOf(context) ?? false;
    return PopScope<void>(
      canPop: !isAndroid || hasPreviousPage,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop ||
            !isAndroid ||
            hasPreviousPage ||
            !widget.isAuthenticated()) return;
        if (MediaQuery.viewInsetsOf(context).bottom > 0) {
          FocusManager.instance.primaryFocus?.unfocus();
          return;
        }
        if (widget.atDashboard) {
          _confirmExit();
        } else if (!GoRouter.of(context).canPop()) {
          GoRouter.of(context).go('/dashboard');
        }
      },
      child: widget.child,
    );
  }
}
