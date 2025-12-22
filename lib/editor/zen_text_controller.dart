import 'package:flutter/material.dart';

import '../zen/zen_theme.dart';

class ZenTextController extends TextEditingController {
  ZenTextController({super.text});

  static const Duration _inkDuration = Duration(milliseconds: 140);
  final List<_InkRange> _inkRanges = [];

  void registerInkRange(int start, int length) {
    if (length <= 0) return;
    _inkRanges.add(_InkRange(start, start + length, DateTime.now()));
  }

  bool tickInkRanges() {
    if (_inkRanges.isEmpty) return false;
    final now = DateTime.now();
    _inkRanges.removeWhere((range) => now.difference(range.created) >= _inkDuration);
    return _inkRanges.isNotEmpty;
  }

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
    final now = DateTime.now();
    final inkRanges = _inkRanges.isEmpty
        ? const <_InkRange>[]
        : List<_InkRange>.from(_inkRanges);

    final composing = value.composing;
    if (!withComposing || !composing.isValid || !value.isComposingRangeValid) {
      return TextSpan(
        style: style,
        children: _applyInkRuns(runs, style, inkRanges, now),
      );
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
      children: _applyInkRuns(underlinedRuns, style, inkRanges, now),
    );
  }

  List<TextSpan> _applyInkRuns(
    List<_Run> runs,
    TextStyle? baseStyle,
    List<_InkRange> inkRanges,
    DateTime now,
  ) {
    if (inkRanges.isEmpty) {
      return [for (final r in runs) TextSpan(text: r.text, style: r.style)];
    }

    final spans = <TextSpan>[];
    var offset = 0;
    for (final run in runs) {
      final runStart = offset;
      final runEnd = runStart + run.text.length;
      offset = runEnd;

      final overlaps = inkRanges.where((range) => range.start < runEnd && range.end > runStart).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
      if (overlaps.isEmpty) {
        spans.add(TextSpan(text: run.text, style: run.style));
        continue;
      }

      var localStart = 0;
      for (final range in overlaps) {
        final segStart = (range.start - runStart).clamp(0, run.text.length);
        final segEnd = (range.end - runStart).clamp(0, run.text.length);

        if (segStart > localStart) {
          spans.add(TextSpan(text: run.text.substring(localStart, segStart), style: run.style));
        }

        if (segEnd > segStart) {
          final style = run.style ?? baseStyle ?? const TextStyle();
          final baseColor = style.color ?? const Color(0xFFFFFFFF);
          final elapsed = now.difference(range.created).inMilliseconds;
          final progress = (elapsed / _inkDuration.inMilliseconds).clamp(0.0, 1.0);
          final eased = Curves.easeOut.transform(progress);
          final alpha = (0.25 + (0.75 * eased)) * baseColor.opacity;
          final faded = baseColor.withValues(alpha: alpha.clamp(0.0, 1.0));
          spans.add(
            TextSpan(
              text: run.text.substring(segStart, segEnd),
              style: style.copyWith(color: faded),
            ),
          );
        }

        localStart = segEnd;
      }

      if (localStart < run.text.length) {
        spans.add(TextSpan(text: run.text.substring(localStart), style: run.style));
      }
    }

    return spans;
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

class _InkRange {
  const _InkRange(this.start, this.end, this.created);
  final int start;
  final int end;
  final DateTime created;
}
