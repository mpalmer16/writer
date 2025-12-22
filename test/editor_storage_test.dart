import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:writer/editor/editor_storage.dart';

void main() {
  test('normalizePath expands home', () {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      return;
    }
    expect(normalizePath('~/Writing'), '$home${Platform.pathSeparator}Writing');
  });

  test('folderTag shows trailing segments', () {
    expect(folderTag('', 1), 'No folder');
    expect(folderTag('/a/b/c', 1), 'c');
    expect(folderTag('/a/b/c', 2), 'b/c');
  });

  test('extractListTitle reads list front matter', () async {
    final dir = await Directory.systemTemp.createTemp('writer_test_');
    final file = File('${dir.path}${Platform.pathSeparator}sample.md');
    await file.writeAsString('''
---
type: list
title: "My:List:"
---

```text
My:List:
```
''');
    final title = await extractListTitle(file.path);
    expect(title, 'My:List:');
    await dir.delete(recursive: true);
  });

  test('extractListTitle ignores non-list or non-md files', () async {
    final dir = await Directory.systemTemp.createTemp('writer_test_');
    final md = File('${dir.path}${Platform.pathSeparator}note.md');
    await md.writeAsString('''
---
type: text
title: "Not a list"
---
''');
    final txt = File('${dir.path}${Platform.pathSeparator}note.txt');
    await txt.writeAsString('Hello');
    expect(await extractListTitle(md.path), isNull);
    expect(await extractListTitle(txt.path), isNull);
    await dir.delete(recursive: true);
  });
}
