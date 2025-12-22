import 'package:flutter_test/flutter_test.dart';

import 'package:writer/editor/editor_document.dart';

void main() {
  test('deriveTitle returns first non-empty line', () {
    const body = '\n\n  \nFirst line\nSecond line';
    expect(deriveTitle(body), 'First line');
  });

  test('slugFromTitle normalizes list titles', () {
    expect(slugFromTitle('Who:These:Belong:To:'), 'who-these-belong-to');
    expect(slugFromTitle('  Hello   World  '), 'hello-world');
    expect(slugFromTitle('**Weird**#Title'), 'weirdtitle');
  });

  test('slugFromTitle falls back to untitled', () {
    expect(slugFromTitle('   '), 'untitled');
    expect(slugFromTitle('---'), 'untitled');
  });

  test('parseTags reads quoted arrays', () {
    expect(parseTags('["one", "two"]'), ['one', 'two']);
    expect(parseTags('[one, two]'), ['one', 'two']);
    expect(parseTags('[]'), isEmpty);
  });

  test('parseDocument reads list metadata and body', () {
    const raw = '''
---
type: list
title: "My:List:"
date: 2024-01-01
tags: ["a", "b"]
---

```text
My:List:

Hello
```
''';
    final parsed = parseDocument(raw, {'type', 'title', 'date'}, 'type');
    expect(parsed.meta['type'], 'list');
    expect(parsed.meta['title'], 'My:List:');
    expect(parsed.meta['date'], '2024-01-01');
    expect(parsed.tags, ['a', 'b']);
    expect(parsed.body.trim(), 'My:List:\n\nHello');
  });

  test('parseDocument defaults to text when no meta', () {
    const raw = 'Just words\nMore words';
    final parsed = parseDocument(raw, {'type', 'title', 'date'}, 'type');
    expect(parsed.meta['type'], 'text');
    expect(parsed.body, raw);
  });

  test('serializeDocument wraps list with front matter and text fence', () {
    const body = 'Line one\nLine two';
    final serialized = serializeDocument(
      body: body,
      isList: true,
      meta: {'type': 'list', 'title': 'My:List:'},
      tags: ['one', 'two'],
    );
    expect(serialized.startsWith('---\n'), isTrue);
    expect(serialized.contains('type: list'), isTrue);
    expect(serialized.contains('title: "My:List:"'), isTrue);
    expect(serialized.contains('tags: ["one", "two"]'), isTrue);
    expect(serialized.contains('```text'), isTrue);
    expect(serialized.contains(body), isTrue);
    expect(serialized.trim().endsWith('```'), isTrue);
  });

  test('quoteIfNeeded only quotes when required', () {
    expect(quoteIfNeeded('plain'), 'plain');
    expect(quoteIfNeeded('has space'), '"has space"');
    expect(quoteIfNeeded('colon:value'), '"colon:value"');
    expect(quoteIfNeeded('hash#tag'), '"hash#tag"');
    expect(quoteIfNeeded('quote"me'), '"quote\\"me"');
  });
}
