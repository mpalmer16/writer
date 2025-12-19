import 'package:flutter/material.dart';

import '../zen/zen_theme.dart';

class ZenTextController extends TextEditingController {
  ZenTextController({String? text}) : super(text: text);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final markerStyle = style?.copyWith(
          color: colors.textFaint.withValues(alpha: 0.38),
          fontWeight: FontWeight.w600,
        ) ??
        TextStyle(
          color: colors.textFaint.withValues(alpha: 0.38),
          fontWeight: FontWeight.w600,
        );

    final runs = _buildRuns(style: style, markerStyle: markerStyle);

    final composing = value.composing;
    if (!withComposing || !composing.isValid || !value.isComposingRangeValid) {
      return TextSpan(style: style, children: [for (final r in runs) TextSpan(text: r.text, style: r.style)]);
    }

    final composingStyle = (style ?? const TextStyle()).merge(
      const TextStyle(decoration: TextDecoration.underline),
    );

    final underlinedRuns = <_Run>[];
    var offset = 0;
    for (final run in runs) {
      final runStart = offset;
      final runEnd = offset + run.text.length;
      offset = runEnd;

      if (composing.end <= runStart || composing.start >= runEnd) {
        underlinedRuns.add(run);
        continue;
      }

      final overlapStart = composing.start.clamp(runStart, runEnd);
      final overlapEnd = composing.end.clamp(runStart, runEnd);
      final localStart = overlapStart - runStart;
      final localEnd = overlapEnd - runStart;

      if (localStart > 0) {
        underlinedRuns.add(_Run(run.text.substring(0, localStart), run.style));
      }

      final merged = (run.style ?? style ?? const TextStyle()).merge(composingStyle);
      underlinedRuns.add(_Run(run.text.substring(localStart, localEnd), merged));

      if (localEnd < run.text.length) {
        underlinedRuns.add(_Run(run.text.substring(localEnd), run.style));
      }
    }

    return TextSpan(
      style: style,
      children: [for (final r in underlinedRuns) TextSpan(text: r.text, style: r.style)],
    );
  }

  List<_Run> _buildRuns({TextStyle? style, required TextStyle markerStyle}) {
    final text = value.text;
    if (text.isEmpty) return const [];

    final baseStyle = style ?? const TextStyle();
    final runs = <_Run>[];

    var bold = false;
    var italic = false;
    var i = 0;

    while (i < text.length) {
      if (text.startsWith('**', i)) {
        runs.add(_Run('**', markerStyle));
        bold = !bold;
        i += 2;
        continue;
      }

      if (text.codeUnitAt(i) == 42 /* * */) {
        runs.add(_Run('*', markerStyle));
        italic = !italic;
        i += 1;
        continue;
      }

      final start = i;
      while (i < text.length && !text.startsWith('**', i) && text.codeUnitAt(i) != 42) {
        i += 1;
      }

      if (start == i) continue;
      final chunk = text.substring(start, i);

      var chunkStyle = baseStyle;
      if (bold) chunkStyle = chunkStyle.copyWith(fontWeight: FontWeight.w700);
      if (italic) chunkStyle = chunkStyle.copyWith(fontStyle: FontStyle.italic);

      runs.add(_Run(chunk, chunkStyle));
    }

    return runs;
  }
}

class _Run {
  const _Run(this.text, this.style);
  final String text;
  final TextStyle? style;
}
