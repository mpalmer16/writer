import 'package:flutter/widgets.dart';

class TextMetrics {
  const TextMetrics({required this.words, required this.characters});

  final int words;
  final int characters;

  factory TextMetrics.fromText(String text) {
    final trimmed = text.trim();
    final words = trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
    return TextMetrics(words: words, characters: text.characters.length);
  }
}

class ParsedDocument {
  const ParsedDocument({
    required this.body,
    required this.meta,
    required this.tags,
  });

  final String body;
  final Map<String, String> meta;
  final List<String> tags;
}

String deriveTitle(String body) {
  final lines = body.split('\n');
  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return '';
}

String slugFromTitle(String title) {
  var t = title.trim();
  if (t.endsWith(':')) {
    t = t.substring(0, t.length - 1);
  }
  t = t.replaceAll(':', '-');
  t = t.replaceAll(RegExp(r'\s+'), '-');
  t = t.replaceAll(RegExp(r'[^a-zA-Z0-9\\-]'), '');
  t = t.replaceAll(RegExp(r'-{2,}'), '-');
  t = t.replaceAll(RegExp(r'^-+|-+$'), '');
  if (t.isEmpty) return 'untitled';
  return t.toLowerCase();
}

ParsedDocument parseDocument(String raw, Set<String> knownMetaKeys, String metaTypeKey) {
  final lines = raw.split('\n');
  var index = 0;
  final meta = <String, String>{};
  final tags = <String>[];

  if (lines.isNotEmpty && lines.first.trim() == '---') {
    index = 1;
    while (index < lines.length && lines[index].trim() != '---') {
      final line = lines[index];
      final parts = line.split(':');
      if (parts.length >= 2) {
        final key = parts.first.trim();
        final value = line.substring(line.indexOf(':') + 1).trim();
        if (key == 'tags') {
          tags.addAll(parseTags(value));
        } else if (knownMetaKeys.contains(key)) {
          meta[key] = stripQuotes(value);
        }
      }
      index++;
    }
    if (index < lines.length && lines[index].trim() == '---') {
      index++;
    }
  }

  String body = lines.skip(index).join('\n');
  final fenceStart = body.indexOf('```text');
  if (fenceStart != -1) {
    final afterFence = body.substring(fenceStart + '```text'.length);
    final fenceEnd = afterFence.indexOf('```');
    if (fenceEnd != -1) {
      body = afterFence.substring(0, fenceEnd);
      if (body.startsWith('\n')) body = body.substring(1);
    }
  }

  if (meta.isEmpty && fenceStart == -1) {
    meta[metaTypeKey] = 'text';
  }

  return ParsedDocument(body: body, meta: meta, tags: tags);
}

List<String> parseTags(String value) {
  final trimmed = value.trim();
  if (!trimmed.startsWith('[') || !trimmed.endsWith(']')) return [];
  final inner = trimmed.substring(1, trimmed.length - 1);
  if (inner.trim().isEmpty) return [];
  return inner
      .split(',')
      .map((v) => stripQuotes(v.trim()))
      .where((v) => v.isNotEmpty)
      .toList();
}

String stripQuotes(String value) {
  var v = value.trim();
  if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
    v = v.substring(1, v.length - 1);
  }
  return v;
}

String serializeDocument({
  required String body,
  required bool isList,
  required Map<String, String> meta,
  required List<String> tags,
}) {
  if (!isList) {
    return body;
  }
  final buffer = StringBuffer();
  buffer.writeln('---');
  for (final entry in meta.entries) {
    if (entry.value.trim().isEmpty) continue;
    buffer.writeln('${entry.key}: ${quoteIfNeeded(entry.value)}');
  }
  if (tags.isNotEmpty) {
    final tagList = tags.map((t) => '"${t.replaceAll('"', '\\"')}"').join(', ');
    buffer.writeln('tags: [$tagList]');
  }
  buffer.writeln('---');
  buffer.writeln();
  buffer.writeln('```text');
  buffer.write(body);
  if (!body.endsWith('\n')) buffer.writeln();
  buffer.writeln('```');
  return buffer.toString();
}

String quoteIfNeeded(String value) {
  final needsQuotes = value.contains(':') || value.contains('#') || value.contains('"') || value.contains(' ');
  if (!needsQuotes) return value;
  final escaped = value.replaceAll('"', '\\"');
  return '"$escaped"';
}
