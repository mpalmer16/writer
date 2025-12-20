import 'dart:io';

import 'editor_document.dart';
import 'editor_storage.dart';

class EditorOpenResult {
  const EditorOpenResult({
    required this.path,
    required this.document,
  });

  final String path;
  final ParsedDocument document;
}

class EditorFileService {
  const EditorFileService();

  Future<EditorOpenResult> openDocument(
    String path, {
    required Set<String> knownMetaKeys,
    required String metaTypeKey,
  }) async {
    final normalized = normalizePath(path);
    final contents = await readTextFile(normalized);
    final parsed = parseDocument(contents, knownMetaKeys, metaTypeKey);
    return EditorOpenResult(path: normalized, document: parsed);
  }

  Future<String> saveDocument({
    required String path,
    required String body,
    required bool isList,
    required Map<String, String> meta,
    required List<String> tags,
  }) async {
    final normalized = normalizePath(path);
    final file = File(normalized);
    await file.parent.create(recursive: true);
    final serialized = serializeDocument(
      body: body,
      isList: isList,
      meta: meta,
      tags: tags,
    );
    await writeTextFile(normalized, serialized);
    return normalized;
  }

  Future<void> deleteDocument(String path) async {
    await deleteFilePath(path);
  }
}
