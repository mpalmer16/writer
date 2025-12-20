import 'dart:convert';
import 'dart:io';

import 'editor_document.dart';

class FileNode {
  const FileNode({
    required this.path,
    required this.name,
    required this.isDir,
    required this.title,
  });

  final String path;
  final String name;
  final bool isDir;
  final String? title;
}

Future<List<FileNode>> listDirectory(String path) async {
  try {
    final dir = Directory(normalizePath(path));
    if (!await dir.exists()) return [];
    final entities = await dir.list(followLinks: false).toList();
    final nodes = <FileNode>[];
    for (final entity in entities) {
      final name = entity.uri.pathSegments.isNotEmpty
          ? entity.uri.pathSegments.last.replaceAll('/', '')
          : entity.path;
      if (name.startsWith('.')) continue;
      final isDir = entity is Directory;
      String? title;
      if (!isDir) {
        title = await extractListTitle(entity.path);
      }
      nodes.add(FileNode(path: entity.path, name: name, isDir: isDir, title: title));
    }
    nodes.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return nodes;
  } catch (_) {
    return [];
  }
}

Future<String?> extractListTitle(String path) async {
  if (!path.toLowerCase().endsWith('.md')) return null;
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.openRead(0, 4096).fold<List<int>>([], (a, b) => a..addAll(b));
    final snippet = utf8.decode(bytes, allowMalformed: true);
    if (!snippet.startsWith('---')) return null;
    final end = snippet.indexOf('\n---');
    if (end == -1) return null;
    final front = snippet.substring(0, end).split('\n');
    var type = '';
    var title = '';
    for (final line in front) {
      if (line.startsWith('type:')) {
        type = line.substring(5).trim();
      } else if (line.startsWith('title:')) {
        title = stripQuotes(line.substring(6).trim());
      }
    }
    if (type.toLowerCase() != 'list') return null;
    if (title.isEmpty) return null;
    return title;
  } catch (_) {
    return null;
  }
}

String normalizePath(String path) {
  final trimmed = path.trim();
  if (trimmed.startsWith('~')) {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return trimmed.replaceFirst('~', home);
    }
  }
  return trimmed;
}

String folderTag(String path, int depth) {
  if (path.trim().isEmpty) return 'No folder';
  final parts = path.split(Platform.pathSeparator).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return path;
  final take = depth.clamp(1, parts.length);
  return parts.skip(parts.length - take).join('/');
}

Future<String> readTextFile(String path) async {
  final file = File(path);
  return file.readAsString();
}

Future<void> writeTextFile(String path, String contents) async {
  final file = File(path);
  await file.writeAsString(contents);
}

Future<void> deleteFilePath(String path) async {
  final file = File(path);
  await file.delete();
}
