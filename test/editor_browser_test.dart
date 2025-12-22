import 'package:flutter_test/flutter_test.dart';

import 'package:writer/editor/editor_browser.dart';

void main() {
  test('addRecentFile trims and de-duplicates', () {
    final next = addRecentFile(['a', 'b'], ' b ');
    expect(next, ['b', 'a']);
  });

  test('addRecentFile respects limit', () {
    final next = addRecentFile(['a', 'b', 'c'], 'd', limit: 3);
    expect(next, ['d', 'a', 'b']);
  });

  test('removeRecentFile drops match', () {
    final next = removeRecentFile(['a', 'b', 'c'], 'b');
    expect(next, ['a', 'c']);
  });

  test('loadFolderNodes returns empty for blank path', () async {
    final nodes = await loadFolderNodes('   ');
    expect(nodes, isEmpty);
  });
}
