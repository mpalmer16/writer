import 'package:flutter/material.dart';

import '../zen/zen_theme.dart';

enum QuitChoice { cancel, discard, save }

Future<bool> confirmDiscardChanges({
  required BuildContext context,
  required String displayName,
}) async {
  final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: colors.surface2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Unsaved changes'),
        content: Text(
          'You have unsaved changes in “$displayName”. Do you want to discard them?',
          style: TextStyle(color: colors.textMuted.withValues(alpha: 0.92)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      );
    },
  );

  return result ?? false;
}

Future<QuitChoice?> confirmQuit({
  required BuildContext context,
  required String displayName,
}) async {
  final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
  return showDialog<QuitChoice>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: colors.surface2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Quit Writer?'),
        content: Text(
          'You have unsaved changes in “$displayName”.',
          style: TextStyle(color: colors.textMuted.withValues(alpha: 0.92)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(QuitChoice.cancel),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(QuitChoice.discard),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(QuitChoice.save),
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
}
