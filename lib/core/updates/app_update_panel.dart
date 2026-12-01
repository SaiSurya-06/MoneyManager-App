import 'package:flutter/material.dart';

import 'app_update_service.dart';

class AppUpdatePanel extends StatefulWidget {
  const AppUpdatePanel({super.key});

  @override
  State<AppUpdatePanel> createState() => _AppUpdatePanelState();
}

class _AppUpdatePanelState extends State<AppUpdatePanel> {
  final _updates = AppUpdateService.instance;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _updates.initialize();
    } catch (_) {
      // The current app remains usable when the platform service is unavailable.
    }
  }

  String _size(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _updates,
      builder: (context, _) {
        final release = _updates.available;
        final checked = _updates.lastChecked;
        final formattedCheck = checked == null
            ? 'Never'
            : '${MaterialLocalizations.of(context).formatShortDate(checked.toLocal())} ${TimeOfDay.fromDateTime(checked.toLocal()).format(context)}';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('App Updates',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                    'Installed version ${_updates.currentVersion} · Build ${_updates.currentCode}'),
                if (_updates.production) ...[
                  Text('Last checked: $formattedCheck'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Check for updates automatically'),
                    value: _updates.automatic,
                    onChanged: _updates.setAutomatic,
                  ),
                  TextButton(
                    onPressed: _updates.checking ||
                            _updates.downloading ||
                            _updates.ready
                        ? null
                        : () => _updates.check(manual: true),
                    child: const Text('Check for Updates'),
                  ),
                  if (release != null) ...[
                    Text(
                        'Version ${release.version} · Build ${release.code} · ${_size(release.size)}'),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Release notes'),
                          scrollable: true,
                          content: Text(release.notes),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close')),
                          ],
                        ),
                      ),
                      child: const Text('Release Notes'),
                    ),
                    if (_updates.downloading) ...[
                      LinearProgressIndicator(
                          value: (_updates.received / release.size)
                              .clamp(0, 1)
                              .toDouble()),
                      Text(
                          '${(_updates.received * 100 / release.size).clamp(0, 100).toStringAsFixed(0)}% · ${_size(_updates.received)} of ${_size(release.size)}'),
                      TextButton(
                          onPressed: _updates.cancel,
                          child: const Text('Cancel')),
                    ] else if (_updates.ready)
                      FilledButton(
                          onPressed: _updates.install,
                          child: const Text('Install Update'))
                    else
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: _updates.download,
                            child: Text(_updates.received > 0
                                ? 'Retry Download'
                                : 'Update Now'),
                          ),
                          TextButton(
                            onPressed: _updates.remindLater,
                            child: const Text('Remind Me Later'),
                          ),
                        ],
                      ),
                  ],
                  if (_updates.status != null)
                    Semantics(liveRegion: true, child: Text(_updates.status!)),
                ] else
                  const Text(
                      'Production updates are disabled for this installation.'),
              ],
            ),
          ),
        );
      },
    );
  }
}
