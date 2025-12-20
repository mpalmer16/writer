import 'editor_storage.dart';

List<String> addRecentFile(
  List<String> current,
  String path, {
  int limit = 10,
}) {
  final normalized = path.trim();
  if (normalized.isEmpty) return current;
  final next = List<String>.from(current);
  next.remove(normalized);
  next.insert(0, normalized);
  if (next.length > limit) {
    return next.take(limit).toList();
  }
  return next;
}

List<String> removeRecentFile(List<String> current, String path) {
  final next = List<String>.from(current);
  next.remove(path);
  return next;
}

Future<List<FileNode>> loadFolderNodes(String writingFolder) async {
  if (writingFolder.trim().isEmpty) return [];
  return listDirectory(writingFolder);
}
