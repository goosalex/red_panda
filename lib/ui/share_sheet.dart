import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// "Add to Red Panda": text shared from another app (Android share target),
/// split into items the user can untick before adding. Returns the items to
/// add, or null when cancelled. iOS shows the same in its share extension
/// (ios/RedPandaShare/ShareView.swift).
Future<List<String>?> showShareSheet(BuildContext context, List<String> items) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ShareSheet(items: items),
  );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.items});
  final List<String> items;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  late final _included = List<bool>.filled(widget.items.length, true);

  List<String> get _chosen => [
        for (var i = 0; i < widget.items.length; i++)
          if (_included[i]) widget.items[i],
      ];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final count = _chosen.length;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.shareTitle, style: t.titleMedium),
            ),
            if (widget.items.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(l.shareNothing))
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.items.length,
                  itemBuilder: (_, i) => CheckboxListTile(
                    value: _included[i],
                    onChanged: (v) => setState(() => _included[i] = v ?? false),
                    title: Text(widget.items[i], maxLines: 4, overflow: TextOverflow.ellipsis),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                  ),
                  const SizedBox(width: 8),
                  if (widget.items.isNotEmpty)
                    FilledButton(
                      onPressed: count == 0 ? null : () => Navigator.pop(context, _chosen),
                      child: Text(l.shareAdd(count)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
