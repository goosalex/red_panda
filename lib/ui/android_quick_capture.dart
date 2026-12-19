import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../platform/compose_requests.dart';
import 'readable.dart';

/// Quick capture on Android: Quick Settings tiles (with buttons that ask the
/// system to add them), the launcher icon's shortcuts and the share sheet.
/// The iOS page (Lock Screen, Control Centre, Action Button, Siri) is
/// QuickCapturePage in settings_screen.dart.
class AndroidQuickCapturePage extends StatelessWidget {
  const AndroidQuickCapturePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    Widget spot(IconData icon, String title, String how, [List<Widget> actions = const []]) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(how, style: t.bodyMedium),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ],
          ),
          isThreeLine: true,
        );
    return Scaffold(
      appBar: AppBar(title: Text(l.settingsQuickCapture)),
      body: ListView(
        padding: readableInsets(context),
        children: [
          spot(Icons.tune, l.captureTiles, l.captureTilesHow, [
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_note),
              label: Text(l.captureAddTileText),
              onPressed: () => ComposeRequests.addTile('text'),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.shopping_basket_outlined),
              label: Text(l.captureAddTileBasket),
              onPressed: () => ComposeRequests.addTile('basket'),
            ),
          ]),
          const Divider(),
          spot(Icons.apps, l.captureAppShortcuts, l.captureAppShortcutsHow),
          const Divider(),
          spot(Icons.share_outlined, l.captureShare, l.captureShareHow),
        ],
      ),
    );
  }
}
