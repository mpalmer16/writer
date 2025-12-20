import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'zen_text_controller.dart';
import '../weather/weather_service.dart';
import '../zen/noise_overlay.dart';
import '../zen/zen_theme.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.themeIndex,
    required this.onThemeSelected,
    required this.themeOptions,
  });

  final int themeIndex;
  final ValueChanged<int> onThemeSelected;
  final List<ZenThemeColors> themeOptions;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  static const MethodChannel _windowChannel = MethodChannel('writer/window');
  static const double _drawerWidth = 280;
  static const String _metaTypeKey = 'type';
  static const String _metaTitleKey = 'title';
  static const String _metaDateKey = 'date';
  static const Set<String> _knownMetaKeys = {
    _metaTypeKey,
    _metaTitleKey,
    _metaDateKey,
  };
  final _controller = ZenTextController();
  final _editorFocus = FocusNode();

  Timer? _metricsDebounce;
  _TextMetrics _metrics = const _TextMetrics(words: 0, characters: 0);

  Timer? _topChromeHideTimer;
  Timer? _bottomChromeHideTimer;
  bool _topChromeVisible = false;
  bool _bottomChromeVisible = false;
  bool _themeMenuOpen = false;
  bool _lineHeightMenuOpen = false;
  bool _fontSizeMenuOpen = false;
  bool _browserOpen = false;

  static const double _baseFontSize = 18;
  static const double _baseLineHeight = 1.5;
  double _fontSize = _baseFontSize;
  double _lineHeight = _baseLineHeight;
  bool _typingBold = false;
  bool _typingItalic = false;
  String _fontFamily = _fontChoices[1];
  double _listMaxWidth = 0;

  static const List<String> _fontChoices = [
    'Palatino',
    'Helvetica Neue',
    'Menlo',
    'Georgia',
  ];

  final WeatherService _weatherService = WeatherService();
  WeatherSnapshot? _weather;
  bool _weatherLoading = false;
  bool _weatherMenuOpen = false;
  List<WeatherLocation> _weatherLocations = [];
  String? _weatherLocationId;

  String? _filePath;
  bool _dirty = false;
  bool _suppressDirty = false;
  String _writingFolder = '';
  List<String> _recentFiles = [];
  bool _loadingTree = false;
  List<_FileNode> _rootNodes = [];
  final Map<String, List<_FileNode>> _childrenCache = {};
  final Set<String> _expandedDirs = {};
  final Map<String, String> _meta = {
    _metaTypeKey: 'list',
    _metaTitleKey: '',
    _metaDateKey: '',
  };
  bool _titleAuto = true;
  List<String> _tags = [];

  ZenThemeColors get _colors =>
      Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;

  String get _fileType => (_meta[_metaTypeKey] ?? '').trim().toLowerCase();
  bool get _isList => _fileType == 'list';

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _editorFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _recomputeMetrics();
    _resetMetadata();
    _loadConfig();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editorFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _metricsDebounce?.cancel();
    _topChromeHideTimer?.cancel();
    _bottomChromeHideTimer?.cancel();
    _controller.dispose();
    _editorFocus.dispose();
    _weatherService.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_suppressDirty) return;
    if (!_dirty) {
      setState(() => _dirty = true);
    }
    _syncTitleFromBody();
    _metricsDebounce?.cancel();
    _metricsDebounce = Timer(const Duration(milliseconds: 120), _recomputeMetrics);
  }

  void _recomputeMetrics() {
    final text = _controller.text;
    setState(() {
      _metrics = _TextMetrics.fromText(text);
    });
  }

  String _configPath() {
    final home = Platform.environment['HOME'] ?? '';
    if (home.isEmpty) return '.writer/config.json';
    return '$home${Platform.pathSeparator}.writer${Platform.pathSeparator}config.json';
  }

  String _defaultWritingFolder() {
    final home = Platform.environment['HOME'] ?? '';
    if (home.isEmpty) return _defaultDocumentsPath('Writing/Lists');
    return '$home${Platform.pathSeparator}Documents${Platform.pathSeparator}Writing${Platform.pathSeparator}Lists';
  }

  Future<void> _loadConfig() async {
    final configFile = File(_configPath());
    if (await configFile.exists()) {
      try {
        final raw = await configFile.readAsString();
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final folder = data['writingFolder'] as String?;
        final recent = (data['recentFiles'] as List<dynamic>?)?.whereType<String>().toList() ?? [];
        final rawWeather = data['weatherLocations'] as List<dynamic>?;
        final weatherLocations = <WeatherLocation>[];
        if (rawWeather != null) {
          for (final entry in rawWeather) {
            if (entry is Map<String, dynamic>) {
              try {
                weatherLocations.add(WeatherLocation.fromJson(entry));
              } catch (_) {}
            }
          }
        }
        final weatherSelected = data['weatherSelected'] as String?;
        if (mounted) {
          setState(() {
            _writingFolder = folder?.trim().isNotEmpty == true
                ? _normalizePath(folder!.trim())
                : _defaultDocumentsPath('');
            _recentFiles = recent;
            _weatherLocations = weatherLocations;
            _weatherLocationId = weatherSelected;
          });
        }
      } catch (_) {}
    }

    if (_writingFolder.isEmpty) {
      _writingFolder = _defaultWritingFolder();
    }

    await _loadRootNodes();
    await _refreshWeather(initial: true);
  }

  Future<void> _saveConfig() async {
    final configFile = File(_configPath());
    await configFile.parent.create(recursive: true);
    final payload = <String, dynamic>{
      'writingFolder': _writingFolder,
      'recentFiles': _recentFiles,
      'weatherLocations': _weatherLocations.map((loc) => loc.toJson()).toList(),
      'weatherSelected': _weatherLocationId,
    };
    await configFile.writeAsString(jsonEncode(payload));
  }

  String get _displayName {
    final path = _filePath;
    if (_isList) {
      final title = (_meta[_metaTitleKey] ?? '').trim();
      if (title.isNotEmpty) return title;
    }
    if (path == null || path.trim().isEmpty) return 'Untitled';
    return path.split(Platform.pathSeparator).last;
  }

  Future<void> _newDocument() async {
    if (!await _confirmLoseUnsavedChangesIfNeeded()) return;
    setState(() {
      _filePath = null;
      _dirty = false;
    });
    _suppressDirty = true;
    _controller.text = '';
    _suppressDirty = false;
    _resetMetadata();
    _recomputeMetrics();
    _editorFocus.requestFocus();
  }

  Future<void> _openDocumentAtPath(String path) async {
    if (!await _confirmLoseUnsavedChangesIfNeeded()) return;
    try {
      final normalized = _normalizePath(path);
      final file = File(normalized);
      final contents = await file.readAsString();
      final parsed = _parseDocument(contents);
      setState(() {
        _filePath = normalized;
        _dirty = false;
      });
      _suppressDirty = true;
      _controller.text = parsed.body;
      _suppressDirty = false;
      _applyParsedMetadata(parsed);
      _recomputeMetrics();
      _editorFocus.requestFocus();
      _addRecent(normalized);
      _showToast('Opened “$_displayName”.');
    } catch (e) {
      _showToast('Could not open that file. ${e.runtimeType}');
    }
  }

  Future<void> _deleteFile(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      _showToast('File not found.');
      return;
    }

    final name = path.split(Platform.pathSeparator).last;
    final colors = _colors;
    if (!mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: colors.surface2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Delete file?'),
          content: Text(
            'Delete “$name”? This cannot be undone.',
            style: TextStyle(color: colors.textMuted.withValues(alpha: 0.92)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      await file.delete();
      if (_filePath == path) {
        setState(() {
          _filePath = null;
          _dirty = false;
        });
        _suppressDirty = true;
        _controller.text = '';
        _suppressDirty = false;
        _recomputeMetrics();
      }
      _recentFiles.remove(path);
      await _saveConfig();
      await _loadRootNodes();
      _showToast('Deleted “$name”.');
    } catch (_) {
      _showToast('Could not delete that file.');
    }
  }

  Future<void> _maximizeWindow() async {
    try {
      await _windowChannel.invokeMethod('maximize');
    } catch (e) {
      _showToast('Could not resize the window. ${e.runtimeType}');
    }
  }

  Future<void> _restoreWindow() async {
    try {
      await _windowChannel.invokeMethod('restore');
    } catch (e) {
      _showToast('Could not restore the window. ${e.runtimeType}');
    }
  }

  Future<void> _openDocument() async {
    final path = await _promptForPath(
      title: 'Open',
      actionLabel: 'Open',
      initialPath: _filePath ?? _defaultOpenPath('draft.txt'),
      hintText: '/Users/you/Documents/draft.txt',
    );
    if (path == null) return;

    await _openDocumentAtPath(path);
  }

  Future<void> _saveDocument({required bool saveAs}) async {
    String? path = _filePath;
    if (saveAs || path == null || path.trim().isEmpty) {
      if (_filePath == null) {
        _ensureMetadataDefaults(_controller.text);
      }
      path = await _promptForPath(
        title: 'Save',
        actionLabel: 'Save',
        initialPath: path ?? _defaultOpenPath(_suggestFileName()),
        hintText: '/Users/you/Documents/untitled.txt',
      );
      if (path == null) return;
    }

    try {
      final normalized = _normalizePath(path);
      final file = File(normalized);
      await file.parent.create(recursive: true);
      final body = _controller.text;
      _ensureMetadataDefaults(body);
      final serialized = _serializeDocument(body);
      await file.writeAsString(serialized);
      setState(() {
        _filePath = normalized;
        _dirty = false;
      });
      _addRecent(normalized);
      await _loadRootNodes();
      _showToast('Saved “$_displayName”.');
    } catch (e) {
      _showToast('Could not save that file. ${e.runtimeType}');
    }
  }

  Future<void> _quitApp() async {
    if (_dirty) {
      final colors = _colors;
      final choice = await showDialog<_QuitChoice>(
        context: context,
        builder: (context) {
          return AlertDialog(
            backgroundColor: colors.surface2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text('Quit Writer?'),
            content: Text(
              'You have unsaved changes in “$_displayName”.',
              style: TextStyle(color: colors.textMuted.withValues(alpha: 0.92)),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(_QuitChoice.cancel),
                child: const Text('Cancel'),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(_QuitChoice.discard),
                child: const Text('Discard'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_QuitChoice.save),
                child: const Text('Save'),
              ),
            ],
          );
        },
      );

      if (choice == null || choice == _QuitChoice.cancel) return;
      if (choice == _QuitChoice.save) {
        await _saveDocument(saveAs: false);
        if (_dirty) return;
      }
    }

    exit(0);
  }

  Future<bool> _confirmLoseUnsavedChangesIfNeeded() async {
    if (!_dirty) return true;

    final colors = _colors;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: colors.surface2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Unsaved changes'),
          content: Text(
            'You have unsaved changes in “$_displayName”. Do you want to discard them?',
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

  String _defaultDocumentsPath(String fileName) {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return fileName;
    return '$home${Platform.pathSeparator}Documents${Platform.pathSeparator}$fileName';
  }

  String _defaultOpenPath(String fileName) {
    if (_writingFolder.trim().isEmpty) return _defaultDocumentsPath(fileName);
    return '$_writingFolder${Platform.pathSeparator}$fileName';
  }

  void _resetMetadata() {
    final date = _currentDateString();
    setState(() {
      _meta[_metaTypeKey] =
          _meta[_metaTypeKey]?.isNotEmpty == true ? _meta[_metaTypeKey]! : 'list';
      _meta[_metaTitleKey] = '';
      _meta[_metaDateKey] = date;
      _tags = [];
      _titleAuto = true;
    });
  }

  void _ensureMetadataDefaults(String body) {
    if (!_isList) return;
    if ((_meta[_metaDateKey] ?? '').trim().isEmpty) {
      _meta[_metaDateKey] = _currentDateString();
    }
    if ((_meta[_metaTypeKey] ?? '').trim().isEmpty) {
      _meta[_metaTypeKey] = 'list';
    }
    if (_titleAuto &&
        ((_meta[_metaTitleKey] ?? '').trim().isEmpty ||
            _meta[_metaTitleKey] == 'Untitled')) {
      final derived = _deriveTitle(body);
      _meta[_metaTitleKey] = derived.isEmpty ? 'Untitled' : derived;
    }
  }

  void _syncTitleFromBody() {
    if (!_titleAuto) return;
    if (!_isList) return;
    final derived = _deriveTitle(_controller.text);
    if (derived.isEmpty) return;
    setState(() => _meta[_metaTitleKey] = derived);
  }

  String _currentDateString() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  String _deriveTitle(String body) {
    final lines = body.split('\n');
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }

  String _suggestFileName() {
    if (!_isList) {
      return 'untitled.txt';
    }
    final date = (_meta[_metaDateKey] ?? '').trim();
    final base = (date.isEmpty || date.toLowerCase() == 'unknown') ? 'undated' : date;
    final title = (_meta[_metaTitleKey] ?? '').trim().isEmpty
        ? _deriveTitle(_controller.text)
        : _meta[_metaTitleKey]!;
    final slug = _slugFromTitle(title);
    return '${base}__$slug.md';
  }

  String _slugFromTitle(String title) {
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

  _ParsedDocument _parseDocument(String raw) {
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
            tags.addAll(_parseTags(value));
          } else if (_knownMetaKeys.contains(key)) {
            meta[key] = _stripQuotes(value);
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
      meta[_metaTypeKey] = 'text';
    }

    return _ParsedDocument(body: body, meta: meta, tags: tags);
  }

  List<String> _parseTags(String value) {
    final trimmed = value.trim();
    if (!trimmed.startsWith('[') || !trimmed.endsWith(']')) return [];
    final inner = trimmed.substring(1, trimmed.length - 1);
    if (inner.trim().isEmpty) return [];
    return inner.split(',').map((v) => _stripQuotes(v.trim())).where((v) => v.isNotEmpty).toList();
  }

  String _stripQuotes(String value) {
    var v = value.trim();
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
      v = v.substring(1, v.length - 1);
    }
    return v;
  }

  void _applyParsedMetadata(_ParsedDocument parsed) {
    setState(() {
      for (final entry in parsed.meta.entries) {
        _meta[entry.key] = entry.value;
      }
      _tags = parsed.tags;
      _titleAuto = (_meta[_metaTitleKey] ?? '').trim().isEmpty;
      if (_titleAuto && _isList) {
        _meta[_metaTitleKey] = _deriveTitle(parsed.body);
      }
    });
  }

  String _serializeDocument(String body) {
    if (!_isList) {
      return body;
    }
    final buffer = StringBuffer();
    buffer.writeln('---');
    for (final entry in _meta.entries) {
      if (entry.value.trim().isEmpty) continue;
      buffer.writeln('${entry.key}: ${_quoteIfNeeded(entry.value)}');
    }
    if (_tags.isNotEmpty) {
      final tagList = _tags.map((t) => '"${t.replaceAll('"', '\\"')}"').join(', ');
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

  String _quoteIfNeeded(String value) {
    final needsQuotes = value.contains(':') || value.contains('#') || value.contains('"') || value.contains(' ');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '\\"');
    return '"$escaped"';
  }

  String _normalizePath(String path) {
    final trimmed = path.trim();
    if (trimmed.startsWith('~')) {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        return trimmed.replaceFirst('~', home);
      }
    }
    return trimmed;
  }

  Future<String?> _promptForPath({
    required String title,
    required String actionLabel,
    required String initialPath,
    required String hintText,
  }) async {
    final colors = _colors;
    final controller = TextEditingController(text: initialPath);
    final path = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: colors.surface2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: hintText,
              filled: true,
              fillColor: colors.surface.withValues(alpha: 0.9),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.borderSoft),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.borderSoft),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text.trim()),
              child: Text(actionLabel),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (path == null || path.isEmpty) return null;
    return path;
  }

  Future<String?> _promptForDirectory() async {
    final controller = TextEditingController(text: _writingFolder);
    final colors = _colors;
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: colors.surface2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Set writing folder'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '/Users/you/Google Drive/Writing',
              filled: true,
              fillColor: colors.surface.withValues(alpha: 0.9),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.borderSoft),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.borderSoft),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Use folder'),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.of(context).pop('${controller.text.trim()}::create'),
              child: const Text('Create folder'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result == null || result.isEmpty) return null;
    return result;
  }

  Future<void> _setWritingFolder() async {
    final path = await _promptForDirectory();
    if (path == null) return;
    final create = path.endsWith('::create');
    final normalized = _normalizePath(create ? path.replaceAll('::create', '').trim() : path.trim());
    final dir = Directory(normalized);
    try {
      if (create || !await dir.exists()) {
        await dir.create(recursive: true);
      }
      setState(() => _writingFolder = normalized);
      await _saveConfig();
      await _loadRootNodes();
      _showToast('Folder set to ${_folderLabel(normalized)}');
    } catch (_) {
      _showToast('Could not use that folder.');
    }
  }

  void _addRecent(String path) {
    final normalized = path.trim();
    if (normalized.isEmpty) return;
    setState(() {
      _recentFiles.remove(normalized);
      _recentFiles.insert(0, normalized);
      if (_recentFiles.length > 10) {
        _recentFiles = _recentFiles.take(10).toList();
      }
    });
    _saveConfig();
  }

  Future<void> _loadRootNodes() async {
    if (_writingFolder.trim().isEmpty) return;
    setState(() => _loadingTree = true);
    final nodes = await _listDirectory(_writingFolder);
    if (!mounted) return;
    setState(() {
      _rootNodes = nodes;
      _loadingTree = false;
    });
  }

  Future<List<_FileNode>> _listDirectory(String path) async {
    try {
      final dir = Directory(_normalizePath(path));
      if (!await dir.exists()) return [];
      final entities = await dir.list(followLinks: false).toList();
      final nodes = <_FileNode>[];
      for (final entity in entities) {
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last.replaceAll('/', '')
            : entity.path;
        if (name.startsWith('.')) continue;
        final isDir = entity is Directory;
        String? title;
        if (!isDir) {
          title = await _extractListTitle(entity.path);
        }
        nodes.add(_FileNode(path: entity.path, name: name, isDir: isDir, title: title));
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

  Future<String?> _extractListTitle(String path) async {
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
          title = _stripQuotes(line.substring(6).trim());
        }
      }
      if (type.toLowerCase() != 'list') return null;
      if (title.isEmpty) return null;
      return title;
    } catch (_) {
      return null;
    }
  }

  Future<void> _toggleDir(String path) async {
    if (_expandedDirs.contains(path)) {
      setState(() => _expandedDirs.remove(path));
      return;
    }
    setState(() => _expandedDirs.add(path));
    if (_childrenCache.containsKey(path)) return;
    final children = await _listDirectory(path);
    if (!mounted) return;
    setState(() => _childrenCache[path] = children);
  }

  String _folderLabel(String path) => _folderTag(path, 1);

  String _folderTag(String path, int depth) {
    if (path.trim().isEmpty) return 'No folder';
    final parts = path.split(Platform.pathSeparator).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return path;
    final take = depth.clamp(1, parts.length);
    return parts.skip(parts.length - take).join('/');
  }

  void _showToast(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  WeatherLocation? _resolveSelectedWeatherLocation() {
    if (_weatherLocations.isEmpty) return null;
    if (_weatherLocationId == null || _weatherLocationId!.isEmpty) {
      return _weatherLocations.first;
    }
    for (final location in _weatherLocations) {
      if (location.id == _weatherLocationId) return location;
    }
    return _weatherLocations.first;
  }

  Future<void> _refreshWeather({bool initial = false}) async {
    final selected = _resolveSelectedWeatherLocation();
    if (selected == null) return;
    if (_weatherLocationId != selected.id) {
      if (mounted) {
        setState(() => _weatherLocationId = selected.id);
      }
      await _saveConfig();
    }
    if (mounted) {
      setState(() => _weatherLoading = true);
    }
    try {
      final snapshot = await _weatherService.fetchCurrent(selected);
      if (!mounted) return;
      setState(() => _weather = snapshot);
    } catch (e) {
      if (!initial && mounted) {
        _showToast('Could not refresh weather. ${e.runtimeType}');
      }
    } finally {
      if (mounted) {
        setState(() => _weatherLoading = false);
      }
    }
  }

  Future<void> _setWeatherLocation(WeatherLocation location) async {
    if (_weatherLocationId == location.id) return;
    if (mounted) {
      setState(() => _weatherLocationId = location.id);
    }
    await _saveConfig();
    await _refreshWeather();
  }

  Future<void> _promptAddWeatherLocation() async {
    final zipController = TextEditingController();
    final labelController = TextEditingController();
    _WeatherAddResult? result;
    try {
      result = await showDialog<_WeatherAddResult>(
        context: context,
        builder: (context) {
          final colors = _colors;
          return AlertDialog(
            backgroundColor: colors.surface2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Text('Add location'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: zipController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Zip code',
                      filled: true,
                      fillColor: colors.surface.withValues(alpha: 0.5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.borderSoft),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.borderSoft),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: labelController,
                    decoration: InputDecoration(
                      labelText: 'Label (optional)',
                      filled: true,
                      fillColor: colors.surface.withValues(alpha: 0.5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.borderSoft),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.borderSoft),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pop(
                    _WeatherAddResult(
                      zip: zipController.text,
                      label: labelController.text,
                    ),
                  );
                },
                child: const Text('Add'),
              ),
            ],
          );
        },
      );
    } finally {
      zipController.dispose();
      labelController.dispose();
    }

    if (result == null) return;
    final zip = result.zip.trim();
    if (zip.isEmpty) return;
    if (mounted) {
      setState(() => _weatherLoading = true);
    }
    try {
      final location = await _weatherService.locationFromZip(zip, label: result.label);
      if (!mounted) return;
      setState(() {
        final existing = _weatherLocations.indexWhere((loc) => loc.id == location.id);
        if (existing >= 0) {
          _weatherLocations[existing] = location;
        } else {
          _weatherLocations.add(location);
        }
        _weatherLocationId = location.id;
      });
      await _saveConfig();
      await _refreshWeather();
    } catch (e) {
      if (mounted) {
        _showToast('Could not add that location. ${e.runtimeType}');
      }
    } finally {
      if (mounted) {
        setState(() => _weatherLoading = false);
      }
    }
  }

  void _bumpFontSize(double delta) {
    setState(() {
      _fontSize = (_fontSize + delta).clamp(12.0, 34.0);
    });
  }

  void _setFontSize(double value) {
    setState(() {
      _fontSize = value;
    });
  }

  void _setLineHeight(double value) {
    setState(() {
      _lineHeight = value;
    });
  }

  void _setFontFamily(String value) {
    if (!_fontChoices.contains(value)) return;
    setState(() => _fontFamily = value);
  }

  void _toggleBold() => _applyOrToggleMarker('**', isTypingOn: _typingBold, setTyping: (v) => _typingBold = v);
  void _toggleItalic() => _applyOrToggleMarker('*', isTypingOn: _typingItalic, setTyping: (v) => _typingItalic = v);

  void _applyOrToggleMarker(
    String marker, {
    required bool isTypingOn,
    required void Function(bool) setTyping,
  }) {
    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    final markerLen = marker.length;
    if (!selection.isValid) return;

    if (!selection.isCollapsed) {
      final start = selection.start;
      final end = selection.end;

      final canUnwrap = start >= markerLen &&
          end + markerLen <= text.length &&
          text.substring(start - markerLen, start) == marker &&
          text.substring(end, end + markerLen) == marker;

      if (canUnwrap) {
        final newText = text.substring(0, start - markerLen) +
            text.substring(start, end) +
            text.substring(end + markerLen);
        final newSelection = TextSelection(baseOffset: start - markerLen, extentOffset: end - markerLen);
        _controller.value = value.copyWith(text: newText, selection: newSelection, composing: TextRange.empty);
        return;
      }

      final newText = text.substring(0, start) + marker + text.substring(start, end) + marker + text.substring(end);
      final newSelection = TextSelection(baseOffset: start + markerLen, extentOffset: end + markerLen);
      _controller.value = value.copyWith(text: newText, selection: newSelection, composing: TextRange.empty);
      return;
    }

    final cursor = selection.extentOffset;
    if (cursor < 0 || cursor > text.length) return;

    final insert = marker;
    final newText = text.substring(0, cursor) + insert + text.substring(cursor);
    final newCursor = cursor + insert.length;
    _controller.value = value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursor),
      composing: TextRange.empty,
    );
    setState(() => setTyping(!isTypingOn));
  }

  void _resetFormatting() {
    setState(() {
      _fontSize = _baseFontSize;
      _lineHeight = _baseLineHeight;
      _typingBold = false;
      _typingItalic = false;
      _fontFamily = _fontChoices.first;
      _listMaxWidth = 0;
    });
  }

  void _insertTab() {
    final value = _controller.value;
    final selection = value.selection;
    if (!selection.isValid) return;

    final start = selection.start;
    final end = selection.end;
    final text = value.text;

    const indent = '        ';
    final newText = text.replaceRange(start, end, indent);
    final newOffset = start + indent.length;
    _controller.value = value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
      composing: TextRange.empty,
    );
  }

  void _showTopChrome() {
    _topChromeHideTimer?.cancel();
    if (_topChromeVisible) return;
    setState(() => _topChromeVisible = true);
  }

  void _onThemeMenuOpen() {
    _bottomChromeHideTimer?.cancel();
    if (_bottomChromeVisible && _themeMenuOpen) return;
    setState(() {
      _themeMenuOpen = true;
      _bottomChromeVisible = true;
    });
  }

  void _onThemeMenuClosed() {
    if (!_themeMenuOpen) return;
    setState(() => _themeMenuOpen = false);
    _scheduleHideBottomChrome();
  }

  void _onWeatherMenuOpen() {
    _bottomChromeHideTimer?.cancel();
    if (_bottomChromeVisible && _weatherMenuOpen) return;
    setState(() {
      _weatherMenuOpen = true;
      _bottomChromeVisible = true;
    });
  }

  void _onWeatherMenuClosed() {
    if (!_weatherMenuOpen) return;
    setState(() => _weatherMenuOpen = false);
    _scheduleHideBottomChrome();
  }

  void _onLineHeightMenuOpen() {
    _topChromeHideTimer?.cancel();
    if (_topChromeVisible && _lineHeightMenuOpen) return;
    setState(() {
      _lineHeightMenuOpen = true;
      _topChromeVisible = true;
    });
  }

  void _onLineHeightMenuClosed() {
    if (!_lineHeightMenuOpen) return;
    setState(() => _lineHeightMenuOpen = false);
    _scheduleHideTopChrome();
  }

  void _onFontSizeMenuOpen() {
    _topChromeHideTimer?.cancel();
    if (_topChromeVisible && _fontSizeMenuOpen) return;
    setState(() {
      _fontSizeMenuOpen = true;
      _topChromeVisible = true;
    });
  }

  void _onFontSizeMenuClosed() {
    if (!_fontSizeMenuOpen) return;
    setState(() => _fontSizeMenuOpen = false);
    _scheduleHideTopChrome();
  }

  Future<void> _editMetadata() async {
    final colors = _colors;
    _ensureMetadataDefaults(_controller.text);
    _syncTitleFromBody();
    final metaDraft = Map<String, String>.from(_meta);
    final tagsDraft = List<String>.from(_tags);
    var typeValue = metaDraft[_metaTypeKey] ?? '';
    var titleValue = metaDraft[_metaTitleKey] ?? '';
    var dateValue = metaDraft[_metaDateKey] ?? '';
    final tagController = TextEditingController();
    bool changed = false;
    final types = ['list', 'text'];

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: colors.surface2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: const Text('Metadata'),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _MetaSelectField(
                        label: 'Type',
                        value: typeValue.isEmpty ? 'list' : typeValue,
                        options: types,
                        onChanged: (value) {
                          typeValue = value;
                          changed = true;
                          setState(() {});
                        },
                      ),
                      _MetaField(
                        label: 'Title',
                        initialValue: titleValue,
                        enabled: typeValue == 'list',
                        onChanged: (value) {
                          titleValue = value;
                          changed = true;
                        },
                      ),
                      _MetaField(
                        label: 'Date',
                        initialValue: dateValue,
                        enabled: typeValue == 'list',
                        onChanged: (value) {
                          dateValue = value;
                          changed = true;
                        },
                      ),
                      const SizedBox(height: 12),
                      Text('Tags', style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in tagsDraft)
                            _TagChip(
                              label: tag,
                              onRemove: () {
                                setState(() => tagsDraft.remove(tag));
                                changed = true;
                              },
                            ),
                          if (typeValue == 'list')
                            _TagInputChip(
                              controller: tagController,
                              onAdd: () {
                                final value = tagController.text.trim();
                                if (value.isEmpty) return;
                                if (!tagsDraft.contains(value)) {
                                  setState(() => tagsDraft.add(value));
                                  changed = true;
                                }
                                tagController.clear();
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    metaDraft[_metaTypeKey] = typeValue.trim();
                    metaDraft[_metaTitleKey] = titleValue.trim();
                    metaDraft[_metaDateKey] = dateValue.trim();
                    Navigator.of(context).pop();
                  },
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || !changed) {
      tagController.dispose();
      return;
    }

    setState(() {
      _meta
        ..clear()
        ..addAll(metaDraft);
      _tags = tagsDraft;
      _titleAuto = metaDraft[_metaTitleKey]?.trim().isEmpty ?? true;
    });

    tagController.dispose();
  }

  void _scheduleHideTopChrome() {
    _topChromeHideTimer?.cancel();
    if (_lineHeightMenuOpen || _fontSizeMenuOpen) return;
    _topChromeHideTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      setState(() => _topChromeVisible = false);
    });
  }

  void _showBottomChrome() {
    _bottomChromeHideTimer?.cancel();
    if (_bottomChromeVisible) return;
    setState(() => _bottomChromeVisible = true);
  }

  void _scheduleHideBottomChrome() {
    _bottomChromeHideTimer?.cancel();
    if (_themeMenuOpen || _weatherMenuOpen) return;
    _bottomChromeHideTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      setState(() => _bottomChromeVisible = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors;
    final isList = _isList;
    final shortcuts = <ShortcutActivator, Intent>{
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true): const _NewIntent(),
      const SingleActivator(LogicalKeyboardKey.keyO, meta: true): const _OpenIntent(),
      const SingleActivator(LogicalKeyboardKey.keyS, meta: true): const _SaveIntent(),
      const SingleActivator(LogicalKeyboardKey.keyS, meta: true, shift: true):
          const _SaveAsIntent(),
      const SingleActivator(LogicalKeyboardKey.keyQ, meta: true): const _QuitIntent(),
      const SingleActivator(LogicalKeyboardKey.equal, meta: true): const _IncreaseFontIntent(),
      const SingleActivator(LogicalKeyboardKey.minus, meta: true): const _DecreaseFontIntent(),
      const SingleActivator(LogicalKeyboardKey.digit0, meta: true): const _ResetFormattingIntent(),
      const SingleActivator(LogicalKeyboardKey.keyB, meta: true): const _ToggleBoldIntent(),
      const SingleActivator(LogicalKeyboardKey.keyI, meta: true): const _ToggleItalicIntent(),
      const SingleActivator(LogicalKeyboardKey.tab): const _InsertTabIntent(),
      const SingleActivator(LogicalKeyboardKey.tab, shift: true): const _InsertTabIntent(),
    };

    final actions = <Type, Action<Intent>>{
      _NewIntent: CallbackAction<_NewIntent>(onInvoke: (_) => _newDocument()),
      _OpenIntent: CallbackAction<_OpenIntent>(onInvoke: (_) => _openDocument()),
      _SaveIntent: CallbackAction<_SaveIntent>(onInvoke: (_) => _saveDocument(saveAs: false)),
      _SaveAsIntent:
          CallbackAction<_SaveAsIntent>(onInvoke: (_) => _saveDocument(saveAs: true)),
      _QuitIntent: CallbackAction<_QuitIntent>(onInvoke: (_) => _quitApp()),
      _IncreaseFontIntent: CallbackAction<_IncreaseFontIntent>(onInvoke: (_) => _bumpFontSize(1)),
      _DecreaseFontIntent: CallbackAction<_DecreaseFontIntent>(onInvoke: (_) => _bumpFontSize(-1)),
      _ResetFormattingIntent:
          CallbackAction<_ResetFormattingIntent>(onInvoke: (_) => _resetFormatting()),
      _ToggleBoldIntent: CallbackAction<_ToggleBoldIntent>(onInvoke: (_) => _toggleBold()),
      _ToggleItalicIntent: CallbackAction<_ToggleItalicIntent>(onInvoke: (_) => _toggleItalic()),
      _InsertTabIntent: CallbackAction<_InsertTabIntent>(onInvoke: (_) => _insertTab()),
    };

    final theme = Theme.of(context);
    final editorStyle = theme.textTheme.bodyLarge?.copyWith(
      color: colors.text.withValues(alpha: 0.96),
      fontSize: _fontSize,
      height: _lineHeight,
      fontWeight: FontWeight.w400,
      fontStyle: FontStyle.normal,
      fontFamily: _fontFamily,
    );
    final cursorHeight = _fontSize * 1.05;

    return Shortcuts(
      shortcuts: shortcuts,
      child: Actions(
        actions: actions,
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const _ZenBackdrop(),
                const NoiseOverlay(opacity: 0.07, density: 1.0),
                const _VignetteOverlay(),
                _BrowseDrawer(
                  open: _browserOpen,
                  width: _drawerWidth,
                  writingFolder: _writingFolder,
                  loading: _loadingTree,
                  nodes: _rootNodes,
                  expandedDirs: _expandedDirs,
                  childrenCache: _childrenCache,
                  onToggleDir: _toggleDir,
                  onOpenFile: _openDocumentAtPath,
                  onDeleteFile: _deleteFile,
                  onRefresh: _loadRootNodes,
                  onClose: () => setState(() => _browserOpen = false),
                  onChangeFolder: _setWritingFolder,
                ),
                AnimatedPadding(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.fromLTRB(_browserOpen ? _drawerWidth + 16 : 16, 16, 16, 16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final available = constraints.maxWidth;
                      final maxWidth = isList
                          ? (_listMaxWidth <= 0
                              ? available
                              : _listMaxWidth.clamp(540, available))
                              .toDouble()
                          : available.toDouble();
                      return Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: maxWidth),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: _editorFocus.hasFocus
                                    ? colors.border.withValues(alpha: 0.45)
                                    : colors.borderSoft,
                              ),
                              color: colors.surface.withValues(alpha: 0.34),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              colors.accent.withValues(alpha: 0.045),
                                              colors.accent2.withValues(alpha: 0.03),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
                                    child: TextField(
                                      controller: _controller,
                                      focusNode: _editorFocus,
                                      maxLines: null,
                                      expands: true,
                                      keyboardType: TextInputType.multiline,
                                      decoration: InputDecoration(
                                        border: InputBorder.none,
                                      hintText: 'write…',
                                        hintStyle: TextStyle(
                                          color: colors.textFaint.withValues(alpha: 0.72),
                                          height: 1.62,
                                        ),
                                      ),
                                      style: editorStyle,
                                      cursorWidth: 1.6,
                                      cursorHeight: cursorHeight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Top activation strip.
                Positioned(
                  top: 0,
                  left: _browserOpen ? _drawerWidth : 0,
                  right: 0,
                  height: 16,
                  child: MouseRegion(
                    onEnter: (_) => _showTopChrome(),
                    onExit: (_) => _scheduleHideTopChrome(),
                    child: const SizedBox.expand(),
                  ),
                ),
                // Top menu (hover-revealed).
                Positioned(
                  top: 10,
                  left: _browserOpen ? _drawerWidth : 0,
                  right: 0,
                  child: MouseRegion(
                    onEnter: (_) => _showTopChrome(),
                    onExit: (_) => _scheduleHideTopChrome(),
                    child: Stack(
                      children: [
                        _HoverReveal(
                          visible: _topChromeVisible,
                          alignment: Alignment.topLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                            child: _FormatMenuPill(
                              fontSize: _fontSize,
                              lineHeight: _lineHeight,
                              bold: _typingBold,
                              italic: _typingItalic,
                              fontFamily: _fontFamily,
                              fontChoices: _fontChoices,
                              onFontFamilySelected: _setFontFamily,
                              isList: isList,
                              listMaxWidth: _listMaxWidth,
                              onListWidthAuto: () => setState(() => _listMaxWidth = 0),
                              onListWidthChanged: (value) => setState(() => _listMaxWidth = value),
                              onLineHeightMenuOpen: _onLineHeightMenuOpen,
                              onLineHeightMenuClosed: _onLineHeightMenuClosed,
                              onFontSizeMenuOpen: _onFontSizeMenuOpen,
                              onFontSizeMenuClosed: _onFontSizeMenuClosed,
                              onFontSizeSelected: _setFontSize,
                                  onLineHeightSelected: _setLineHeight,
                                  onToggleBold: _toggleBold,
                                  onToggleItalic: _toggleItalic,
                                  onReset: _resetFormatting,
                                ),
                              ),
                            ),
                          ),
                        ),
                        _HoverReveal(
                          visible: _topChromeVisible,
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: _TopMenuPill(
                              title: _displayName,
                              dirty: _dirty,
                              onNew: _newDocument,
                              onOpen: _openDocument,
                              onSave: () => _saveDocument(saveAs: false),
                              onSaveAs: () => _saveDocument(saveAs: true),
                              onMaximize: _maximizeWindow,
                              onRestore: _restoreWindow,
                              onToggleBrowser: () => setState(() => _browserOpen = !_browserOpen),
                              recentFiles: _recentFiles,
                              onOpenRecent: _openDocumentAtPath,
                              onEditMetadata: _editMetadata,
                              onQuit: _quitApp,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Bottom activation strip.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 18,
                  child: MouseRegion(
                    onEnter: (_) => _showBottomChrome(),
                    onExit: (_) => _scheduleHideBottomChrome(),
                    child: const SizedBox.expand(),
                  ),
                ),
                // Bottom status + shortcuts (hover-revealed).
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  child: MouseRegion(
                    onEnter: (_) => _showBottomChrome(),
                    onExit: (_) => _scheduleHideBottomChrome(),
                    child: _HoverReveal(
                      visible: _bottomChromeVisible,
                      alignment: Alignment.bottomCenter,
                      fromOffset: const Offset(0, 0.12),
                      child: _BottomPill(
                        child: _StatusBar(
                          words: _metrics.words,
                          characters: _metrics.characters,
                          themeIndex: widget.themeIndex,
                          themeOptions: widget.themeOptions,
                          onThemeSelected: widget.onThemeSelected,
                          onThemeMenuOpen: _onThemeMenuOpen,
                          onThemeMenuClosed: _onThemeMenuClosed,
                          weather: _weather,
                          weatherLoading: _weatherLoading,
                          weatherLocations: _weatherLocations,
                          selectedWeatherId: _weatherLocationId,
                          onWeatherSelected: _setWeatherLocation,
                          onWeatherRefresh: _refreshWeather,
                          onWeatherAdd: _promptAddWeatherLocation,
                          onWeatherMenuOpen: _onWeatherMenuOpen,
                          onWeatherMenuClosed: _onWeatherMenuClosed,
                          writingFolder: _writingFolder,
                          onChangeFolder: _setWritingFolder,
                          fileType: _fileType,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VignetteOverlay extends StatelessWidget {
  const _VignetteOverlay();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.0, -0.1),
            radius: 1.05,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.32),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZenBackdrop extends StatelessWidget {
  const _ZenBackdrop();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        gradient: RadialGradient(
          center: const Alignment(0.0, -0.35),
          radius: 1.25,
          colors: [
            const Color(0xFF0C1220),
            colors.background,
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.35),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverReveal extends StatelessWidget {
  const _HoverReveal({
    required this.visible,
    required this.child,
    this.alignment = Alignment.center,
    this.fromOffset = const Offset(0, -0.08),
  });

  final bool visible;
  final Widget child;
  final Alignment alignment;
  final Offset fromOffset;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        offset: visible ? Offset.zero : fromOffset,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          opacity: visible ? 1 : 0,
          child: IgnorePointer(ignoring: !visible, child: child),
        ),
      ),
    );
  }
}

class _TopMenuPill extends StatelessWidget {
  const _TopMenuPill({
    required this.title,
    required this.dirty,
    required this.onNew,
    required this.onOpen,
    required this.onSave,
    required this.onSaveAs,
    required this.onMaximize,
    required this.onRestore,
    required this.onToggleBrowser,
    required this.recentFiles,
    required this.onOpenRecent,
    required this.onEditMetadata,
    required this.onQuit,
  });

  final String title;
  final bool dirty;
  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onSave;
  final VoidCallback onSaveAs;
  final VoidCallback onMaximize;
  final VoidCallback onRestore;
  final VoidCallback onToggleBrowser;
  final List<String> recentFiles;
  final ValueChanged<String> onOpenRecent;
  final VoidCallback onEditMetadata;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.92),
          letterSpacing: 0.2,
        );

    return _ChromePill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Writer', style: style?.copyWith(color: colors.text.withValues(alpha: 0.9))),
          const SizedBox(width: 10),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dirty ? colors.accent.withValues(alpha: 0.9) : colors.borderSoft,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              title,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 10),
          _MenuIconButton(icon: Icons.note_add_rounded, tooltip: 'New (⌘N)', onPressed: onNew),
          _MenuIconButton(icon: Icons.folder_open_rounded, tooltip: 'Open (⌘O)', onPressed: onOpen),
          _MenuIconButton(icon: Icons.save_rounded, tooltip: 'Save (⌘S)', onPressed: onSave),
          _MenuIconButton(
            icon: Icons.save_as_rounded,
            tooltip: 'Save As (⌘⇧S)',
            onPressed: onSaveAs,
          ),
          _MenuIconButton(
            icon: Icons.tune_rounded,
            tooltip: 'Metadata',
            onPressed: onEditMetadata,
          ),
          _RecentMenuButton(recentFiles: recentFiles, onOpen: onOpenRecent),
          _MenuIconButton(
            icon: Icons.view_sidebar_rounded,
            tooltip: 'Browse',
            onPressed: onToggleBrowser,
          ),
          _MenuIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Expand',
            onPressed: onMaximize,
          ),
          _MenuIconButton(
            icon: Icons.remove_rounded,
            tooltip: 'Restore',
            onPressed: onRestore,
          ),
          const SizedBox(width: 4),
          _MenuIconButton(
            icon: Icons.power_settings_new_rounded,
            tooltip: 'Quit (⌘Q)',
            onPressed: onQuit,
          ),
        ],
      ),
    );
  }
}

class _ChromePill extends StatelessWidget {
  const _ChromePill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface.withValues(alpha: 0.55),
            border: Border.all(color: colors.borderSoft),
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 18,
                spreadRadius: 0,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _BottomPill extends StatelessWidget {
  const _BottomPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _ChromePill(child: child);
  }
}

class _MenuIconButton extends StatelessWidget {
  const _MenuIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 18),
      color: colors.textMuted.withValues(alpha: 0.92),
      splashRadius: 18,
      style: IconButton.styleFrom(
        backgroundColor: colors.surface2.withValues(alpha: 0.22),
        hoverColor: colors.surface2.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _RecentMenuButton extends StatelessWidget {
  const _RecentMenuButton({
    required this.recentFiles,
    required this.onOpen,
  });

  final List<String> recentFiles;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    if (recentFiles.isEmpty) {
      return _MenuIconButton(
        icon: Icons.history_rounded,
        tooltip: 'Recent files',
        onPressed: () {},
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'Recent files',
      offset: const Offset(0, 36),
      color: colors.surface2.withValues(alpha: 0.96),
      onSelected: onOpen,
      itemBuilder: (context) {
        return [
          for (final path in recentFiles)
            PopupMenuItem<String>(
              value: path,
              child: Text(path.split(Platform.pathSeparator).last),
            ),
        ];
      },
      child: const _MenuIconButton(
        icon: Icons.history_rounded,
        tooltip: 'Recent files',
        onPressed: _noop,
      ),
    );
  }
}

void _noop() {}

class _FormatMenuPill extends StatelessWidget {
  const _FormatMenuPill({
    required this.fontSize,
    required this.lineHeight,
    required this.bold,
    required this.italic,
    required this.fontFamily,
    required this.fontChoices,
    required this.onFontFamilySelected,
    required this.isList,
    required this.listMaxWidth,
    required this.onListWidthAuto,
    required this.onListWidthChanged,
    required this.onLineHeightMenuOpen,
    required this.onLineHeightMenuClosed,
    required this.onFontSizeMenuOpen,
    required this.onFontSizeMenuClosed,
    required this.onFontSizeSelected,
    required this.onLineHeightSelected,
    required this.onToggleBold,
    required this.onToggleItalic,
    required this.onReset,
  });

  final double fontSize;
  final double lineHeight;
  final bool bold;
  final bool italic;
  final String fontFamily;
  final List<String> fontChoices;
  final ValueChanged<String> onFontFamilySelected;
  final bool isList;
  final double listMaxWidth;
  final VoidCallback onListWidthAuto;
  final ValueChanged<double> onListWidthChanged;
  final VoidCallback onLineHeightMenuOpen;
  final VoidCallback onLineHeightMenuClosed;
  final VoidCallback onFontSizeMenuOpen;
  final VoidCallback onFontSizeMenuClosed;
  final ValueChanged<double> onFontSizeSelected;
  final ValueChanged<double> onLineHeightSelected;
  final VoidCallback onToggleBold;
  final VoidCallback onToggleItalic;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return _ChromePill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _FontMenu(
            value: fontFamily,
            options: fontChoices,
            onSelected: onFontFamilySelected,
          ),
          const SizedBox(width: 6),
          if (isList) ...[
            _WidthMenu(
              value: listMaxWidth,
              onAuto: onListWidthAuto,
              onChanged: onListWidthChanged,
            ),
            const SizedBox(width: 6),
          ],
          _FontSizeMenu(
            value: fontSize,
            onSelected: onFontSizeSelected,
            onMenuOpen: onFontSizeMenuOpen,
            onMenuClosed: onFontSizeMenuClosed,
          ),
          const SizedBox(width: 6),
          _LineHeightMenu(
            value: lineHeight,
            onSelected: onLineHeightSelected,
            onMenuOpen: onLineHeightMenuOpen,
            onMenuClosed: onLineHeightMenuClosed,
          ),
          const SizedBox(width: 6),
          _ToggleMenuIconButton(
            toggled: bold,
            icon: Icons.format_bold_rounded,
            tooltip: 'Bold (⌘B)',
            onPressed: onToggleBold,
          ),
          _ToggleMenuIconButton(
            toggled: italic,
            icon: Icons.format_italic_rounded,
            tooltip: 'Italic (⌘I)',
            onPressed: onToggleItalic,
          ),
          _MenuIconButton(icon: Icons.refresh_rounded, tooltip: 'Reset (⌘0)', onPressed: onReset),
        ],
      ),
    );
  }
}

class _ThemeMenuButton extends StatelessWidget {
  const _ThemeMenuButton({
    required this.currentIndex,
    required this.options,
    required this.onSelected,
    required this.onMenuOpen,
    required this.onMenuClosed,
  });

  final int currentIndex;
  final List<ZenThemeColors> options;
  final ValueChanged<int> onSelected;
  final VoidCallback onMenuOpen;
  final VoidCallback onMenuClosed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return Tooltip(
      message: 'Theme',
      child: GestureDetector(
        onTapDown: (details) async {
          onMenuOpen();
          int? result;
          try {
            final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
            final position = RelativeRect.fromLTRB(
              details.globalPosition.dx,
              details.globalPosition.dy + 8,
              overlay.size.width - details.globalPosition.dx,
              overlay.size.height - details.globalPosition.dy,
            );
            result = await showMenu<int>(
              context: context,
              position: position,
              color: colors.surface2.withValues(alpha: 0.96),
              constraints: const BoxConstraints(minWidth: 34, maxWidth: 40),
              items: [
                for (var i = 0; i < options.length; i++)
                  PopupMenuItem<int>(
                    value: i,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    height: 28,
                    child: Center(
                      child: _ThemeSwatchCircle(
                        colors: options[i],
                        selected: i == currentIndex,
                      ),
                    ),
                  ),
              ],
            );
          } finally {
            onMenuClosed();
          }
          if (result != null) onSelected(result);
        },
        child: _ThemeSwatchCircle(
          colors: options[currentIndex],
          selected: true,
        ),
      ),
    );
  }
}

enum _WeatherMenuAction { add, refresh }

class _WeatherMenuButton extends StatelessWidget {
  const _WeatherMenuButton({
    required this.weather,
    required this.loading,
    required this.locations,
    required this.selectedId,
    required this.onSelected,
    required this.onRefresh,
    required this.onAddLocation,
    required this.onMenuOpen,
    required this.onMenuClosed,
  });

  final WeatherSnapshot? weather;
  final bool loading;
  final List<WeatherLocation> locations;
  final String? selectedId;
  final ValueChanged<WeatherLocation> onSelected;
  final VoidCallback onRefresh;
  final VoidCallback onAddLocation;
  final VoidCallback onMenuOpen;
  final VoidCallback onMenuClosed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final tooltip = _weatherTooltip();
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTapDown: (details) async {
          onMenuOpen();
          Object? result;
          try {
            final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
            final position = RelativeRect.fromLTRB(
              details.globalPosition.dx,
              details.globalPosition.dy + 8,
              overlay.size.width - details.globalPosition.dx,
              overlay.size.height - details.globalPosition.dy,
            );
            result = await showMenu<Object>(
              context: context,
              position: position,
              color: colors.surface2.withValues(alpha: 0.96),
              constraints: const BoxConstraints(minWidth: 180, maxWidth: 240),
              items: _buildMenuItems(context),
            );
          } finally {
            onMenuClosed();
          }

          if (result == null) return;
          if (result is WeatherLocation) {
            onSelected(result);
            return;
          }
          if (result == _WeatherMenuAction.refresh) {
            onRefresh();
          } else if (result == _WeatherMenuAction.add) {
            onAddLocation();
          }
        },
        child: _WeatherPill(
          icon: _iconForWeather(weather),
          loading: loading,
          highlight: weather != null,
        ),
      ),
    );
  }

  List<PopupMenuEntry<Object>> _buildMenuItems(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final entries = <PopupMenuEntry<Object>>[];

    if (weather != null) {
      final currentTemp = weather!.currentTemperature;
      final currentUnit = weather!.currentTemperatureUnit;
      final currentSummary = weather!.currentConditions;
      final nowLine = currentTemp != null ? '$currentTemp$currentUnit • $currentSummary' : currentSummary;
      final unit = weather!.forecastTemperatureUnit;
      final highLabel = weather!.forecastHigh != null ? '${weather!.forecastHigh}$unit' : '--';
      final lowLabel = weather!.forecastLow != null ? '${weather!.forecastLow}$unit' : '--';
      final todayLine = 'High $highLabel  Low $lowLabel';
      final forecastSummary = weather!.forecastSummary;

      entries.add(
        PopupMenuItem<Object>(
          enabled: false,
          child: _WeatherMenuRow(
            label: 'Now',
            value: nowLine,
            style: style,
          ),
        ),
      );
      entries.add(
        PopupMenuItem<Object>(
          enabled: false,
          child: _WeatherMenuRow(
            label: 'Today',
            value: todayLine,
            trailing: forecastSummary,
            style: style,
          ),
        ),
      );
      entries.add(const PopupMenuDivider(height: 8));
    }

    if (locations.isEmpty) {
      entries.add(
        PopupMenuItem<Object>(
          enabled: false,
          child: Text('No locations yet', style: style),
        ),
      );
    } else {
      for (final location in locations) {
        final label = location.zip?.isNotEmpty == true
            ? '${location.name} (${location.zip})'
            : location.name;
        entries.add(
          PopupMenuItem<Object>(
            value: location,
            child: Row(
              children: [
                Icon(
                  location.id == selectedId ? Icons.check_rounded : Icons.place_rounded,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: style)),
              ],
            ),
          ),
        );
      }
    }

    entries.add(const PopupMenuDivider(height: 8));
    entries.add(
      PopupMenuItem<Object>(
        value: _WeatherMenuAction.add,
        child: Row(
          children: [
            const Icon(Icons.add_location_alt_rounded, size: 16),
            const SizedBox(width: 8),
            Text('Add location…', style: style),
          ],
        ),
      ),
    );

    if (locations.isNotEmpty) {
      entries.add(
        PopupMenuItem<Object>(
          value: _WeatherMenuAction.refresh,
          child: Row(
            children: [
              const Icon(Icons.refresh_rounded, size: 16),
              const SizedBox(width: 8),
              Text('Refresh', style: style),
            ],
          ),
        ),
      );
    }

    return entries;
  }

  String _weatherTooltip() {
    if (weather == null) {
      return locations.isEmpty ? 'Add a weather location' : 'Weather unavailable';
    }
    final temp = weather!.currentTemperature != null
        ? '${weather!.currentTemperature}${weather!.currentTemperatureUnit}'
        : weather!.forecastHigh != null
            ? '${weather!.forecastHigh}${weather!.forecastTemperatureUnit}'
            : '--';
    final summary =
        weather!.currentTemperature != null ? weather!.currentConditions : weather!.forecastSummary;
    return '${weather!.locationName} • $temp • $summary';
  }

  IconData _iconForWeather(WeatherSnapshot? snapshot) {
    if (snapshot == null) return Icons.cloud_off_rounded;
    final text = snapshot.currentConditions.toLowerCase().isNotEmpty
        ? snapshot.currentConditions.toLowerCase()
        : snapshot.forecastSummary.toLowerCase();
    if (text.contains('thunder')) return Icons.thunderstorm_rounded;
    if (text.contains('snow') || text.contains('sleet') || text.contains('ice')) {
      return Icons.ac_unit_rounded;
    }
    if (text.contains('rain') || text.contains('showers')) {
      return Icons.grain_rounded;
    }
    if (text.contains('fog') || text.contains('haze') || text.contains('smoke')) {
      return Icons.blur_on_rounded;
    }
    if (text.contains('cloud')) return Icons.cloud_rounded;
    if (text.contains('clear') || text.contains('sun')) {
      return snapshot.isDaytime ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded;
    }
    return Icons.cloud_rounded;
  }
}

class _WeatherPill extends StatelessWidget {
  const _WeatherPill({
    required this.icon,
    required this.loading,
    required this.highlight,
  });

  final IconData icon;
  final bool loading;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final accent = colors.accent.withValues(alpha: 0.9);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlight ? colors.accent.withValues(alpha: 0.24) : colors.surface2.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: highlight ? colors.accent.withValues(alpha: 0.7) : colors.borderSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: SizedBox(
          width: 16,
          height: 16,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: loading
                ? CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(highlight ? accent : colors.textMuted),
                  )
                : Icon(
                    icon,
                    size: 16,
                    color: highlight ? accent : colors.textMuted.withValues(alpha: 0.95),
                  ),
          ),
        ),
      ),
    );
  }
}

class _WeatherMenuRow extends StatelessWidget {
  const _WeatherMenuRow({
    required this.label,
    required this.value,
    this.trailing,
    required this.style,
  });

  final String label;
  final String value;
  final String? trailing;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final labelStyle = style?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.75),
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ) ??
        TextStyle(
          color: colors.textMuted.withValues(alpha: 0.75),
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        );
    final valueStyle = style?.copyWith(
          color: colors.text.withValues(alpha: 0.95),
        ) ??
        TextStyle(color: colors.text.withValues(alpha: 0.95));
    final trailingStyle = style?.copyWith(
          color: colors.textFaint.withValues(alpha: 0.85),
        ) ??
        TextStyle(color: colors.textFaint.withValues(alpha: 0.85));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: labelStyle),
        const SizedBox(height: 2),
        Text(value, style: valueStyle),
        if (trailing != null && trailing!.trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(trailing!, style: trailingStyle),
        ],
      ],
    );
  }
}

class _LineHeightMenu extends StatelessWidget {
  const _LineHeightMenu({
    required this.value,
    required this.onSelected,
    required this.onMenuOpen,
    required this.onMenuClosed,
  });

  final double value;
  final ValueChanged<double> onSelected;
  final VoidCallback onMenuOpen;
  final VoidCallback onMenuClosed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return Tooltip(
      message: 'Line height',
      child: GestureDetector(
        onTapDown: (details) async {
          onMenuOpen();
          double? result;
          try {
            final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
            final position = RelativeRect.fromLTRB(
              details.globalPosition.dx,
              details.globalPosition.dy + 8,
              overlay.size.width - details.globalPosition.dx,
              overlay.size.height - details.globalPosition.dy,
            );
            result = await showMenu<double>(
              context: context,
              position: position,
              color: colors.surface2.withValues(alpha: 0.96),
              constraints: const BoxConstraints(minWidth: 34, maxWidth: 40),
              items: [
                _lineHeightItem(1.0, value),
                _lineHeightItem(1.5, value),
                _lineHeightItem(2.0, value),
              ],
            );
          } finally {
            onMenuClosed();
          }
          if (result != null) onSelected(result);
        },
        child: _LineHeightPill(value: value),
      ),
    );
  }

  PopupMenuItem<double> _lineHeightItem(double option, double current) {
    return PopupMenuItem<double>(
      value: option,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      height: 28,
      child: Center(
        child: Text(
          option == 1.0 ? '1.0' : option == 2.0 ? '2.0' : '1.5',
        ),
      ),
    );
  }
}

class _LineHeightPill extends StatelessWidget {
  const _LineHeightPill({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.92),
          letterSpacing: 0.25,
        );

    final label = value == 1.0 ? '1.0' : value == 2.0 ? '2.0' : '1.5';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.format_line_spacing_rounded, size: 16),
            const SizedBox(width: 6),
            Text(label, style: style),
          ],
        ),
      ),
    );
  }
}

class _FontSizeMenu extends StatelessWidget {
  const _FontSizeMenu({
    required this.value,
    required this.onSelected,
    required this.onMenuOpen,
    required this.onMenuClosed,
  });

  final double value;
  final ValueChanged<double> onSelected;
  final VoidCallback onMenuOpen;
  final VoidCallback onMenuClosed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return Tooltip(
      message: 'Font size',
      child: GestureDetector(
        onTapDown: (details) async {
          onMenuOpen();
          double? result;
          try {
            final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
            final position = RelativeRect.fromLTRB(
              details.globalPosition.dx,
              details.globalPosition.dy + 8,
              overlay.size.width - details.globalPosition.dx,
              overlay.size.height - details.globalPosition.dy,
            );
            result = await showMenu<double>(
              context: context,
              position: position,
              color: colors.surface2.withValues(alpha: 0.96),
              constraints: const BoxConstraints(minWidth: 40, maxWidth: 44),
              items: [
                _fontSizeItem(14, value),
                _fontSizeItem(16, value),
                _fontSizeItem(18, value),
                _fontSizeItem(20, value),
                _fontSizeItem(22, value),
              ],
            );
          } finally {
            onMenuClosed();
          }
          if (result != null) onSelected(result);
        },
        child: _FontSizePill(value: value),
      ),
    );
  }

  PopupMenuItem<double> _fontSizeItem(double option, double current) {
    return PopupMenuItem<double>(
      value: option,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      height: 28,
      child: Center(
        child: Text('${option.toStringAsFixed(0)}px'),
      ),
    );
  }
}

class _FontMenu extends StatelessWidget {
  const _FontMenu({
    required this.value,
    required this.options,
    required this.onSelected,
  });

  final String value;
  final List<String> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return PopupMenuButton<String>(
      tooltip: 'Font',
      offset: const Offset(0, 36),
      color: colors.surface2.withValues(alpha: 0.96),
      onSelected: onSelected,
      itemBuilder: (context) {
        return [
          for (final option in options)
            PopupMenuItem<String>(
              value: option,
              child: Text(option, style: TextStyle(fontFamily: option)),
            ),
        ];
      },
      child: _FontPill(label: value),
    );
  }
}

class _WidthMenu extends StatelessWidget {
  const _WidthMenu({
    required this.value,
    required this.onAuto,
    required this.onChanged,
  });

  final double value;
  final VoidCallback onAuto;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Line width',
      child: GestureDetector(
        onTapDown: (_) {
          showDialog<void>(
            context: context,
            builder: (context) {
              return _WidthDialog(
                initialValue: value,
                onAuto: onAuto,
                onChanged: onChanged,
              );
            },
          );
        },
        child: _WidthPill(label: value <= 0 ? 'Auto' : '${value.toStringAsFixed(0)}px'),
      ),
    );
  }
}

class _WidthPill extends StatelessWidget {
  const _WidthPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.92),
          letterSpacing: 0.25,
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.width_full_rounded, size: 16),
            const SizedBox(width: 6),
            Text(label, style: style),
          ],
        ),
      ),
    );
  }
}

class _WidthDialog extends StatefulWidget {
  const _WidthDialog({
    required this.initialValue,
    required this.onAuto,
    required this.onChanged,
  });

  final double initialValue;
  final VoidCallback onAuto;
  final ValueChanged<double> onChanged;

  @override
  State<_WidthDialog> createState() => _WidthDialogState();
}

class _WidthDialogState extends State<_WidthDialog> {
  late double _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = (widget.initialValue <= 0 ? 740 : widget.initialValue).clamp(540, 980).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return AlertDialog(
      backgroundColor: colors.surface2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text('Line width'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  widget.onAuto();
                  setState(() => _localValue = 740);
                },
                child: const Text('Auto'),
              ),
            ),
            Slider(
              min: 540,
              max: 980,
              divisions: 22,
              value: _localValue,
              onChanged: (next) {
                setState(() => _localValue = next);
                widget.onChanged(next);
              },
            ),
            Text('${_localValue.toStringAsFixed(0)} px'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _FontPill extends StatelessWidget {
  const _FontPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.92),
          letterSpacing: 0.25,
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text(label, style: style),
      ),
    );
  }
}
class _FontSizePill extends StatelessWidget {
  const _FontSizePill({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.92),
          letterSpacing: 0.25,
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.format_size_rounded, size: 16),
            const SizedBox(width: 6),
            Text('${value.toStringAsFixed(0)}px', style: style),
          ],
        ),
      ),
    );
  }
}

class _ThemeSwatchCircle extends StatelessWidget {
  const _ThemeSwatchCircle({
    required this.colors,
    required this.selected,
  });

  final ZenThemeColors colors;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected ? colors.accent.withValues(alpha: 0.75) : colors.borderSoft;
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.accent.withValues(alpha: 0.92),
        border: Border.all(color: borderColor, width: selected ? 1.3 : 1),
        boxShadow: [
          BoxShadow(
            color: colors.accent.withValues(alpha: 0.25),
            blurRadius: 6,
            spreadRadius: 0,
          ),
        ],
      ),
    );
  }
}

class _ToggleMenuIconButton extends StatelessWidget {
  const _ToggleMenuIconButton({
    required this.toggled,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final bool toggled;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 18),
      color: toggled ? colors.text.withValues(alpha: 0.95) : colors.textMuted.withValues(alpha: 0.92),
      splashRadius: 18,
      style: IconButton.styleFrom(
        backgroundColor: toggled
            ? colors.accent.withValues(alpha: 0.18)
            : colors.surface2.withValues(alpha: 0.22),
        hoverColor: colors.surface2.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.words,
    required this.characters,
    required this.themeIndex,
    required this.themeOptions,
    required this.onThemeSelected,
    required this.onThemeMenuOpen,
    required this.onThemeMenuClosed,
    required this.weather,
    required this.weatherLoading,
    required this.weatherLocations,
    required this.selectedWeatherId,
    required this.onWeatherSelected,
    required this.onWeatherRefresh,
    required this.onWeatherAdd,
    required this.onWeatherMenuOpen,
    required this.onWeatherMenuClosed,
    required this.writingFolder,
    required this.onChangeFolder,
    required this.fileType,
  });

  final int words;
  final int characters;
  final int themeIndex;
  final List<ZenThemeColors> themeOptions;
  final ValueChanged<int> onThemeSelected;
  final VoidCallback onThemeMenuOpen;
  final VoidCallback onThemeMenuClosed;
  final WeatherSnapshot? weather;
  final bool weatherLoading;
  final List<WeatherLocation> weatherLocations;
  final String? selectedWeatherId;
  final ValueChanged<WeatherLocation> onWeatherSelected;
  final Future<void> Function({bool initial}) onWeatherRefresh;
  final VoidCallback onWeatherAdd;
  final VoidCallback onWeatherMenuOpen;
  final VoidCallback onWeatherMenuClosed;
  final String writingFolder;
  final VoidCallback onChangeFolder;
  final String fileType;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.textFaint.withValues(alpha: 0.9),
          letterSpacing: 0.2,
        );

    return Row(
      children: [
        Text('$words words', style: style),
        const SizedBox(width: 14),
        Text('$characters chars', style: style),
        const SizedBox(width: 10),
        _TypePill(label: fileType.isEmpty ? 'text' : fileType),
        const SizedBox(width: 8),
        _WeatherMenuButton(
          weather: weather,
          loading: weatherLoading,
          locations: weatherLocations,
          selectedId: selectedWeatherId,
          onSelected: onWeatherSelected,
          onRefresh: () => onWeatherRefresh(),
          onAddLocation: onWeatherAdd,
          onMenuOpen: onWeatherMenuOpen,
          onMenuClosed: onWeatherMenuClosed,
        ),
        const Spacer(),
        _FolderPill(
          label: _folderTagStatic(writingFolder, 1),
          onPressed: onChangeFolder,
        ),
        const SizedBox(width: 8),
        _ThemeMenuButton(
          currentIndex: themeIndex,
          options: themeOptions,
          onSelected: onThemeSelected,
          onMenuOpen: onThemeMenuOpen,
          onMenuClosed: onThemeMenuClosed,
        ),
      ],
    );
  }
}

String _folderTagStatic(String path, int depth) {
  if (path.trim().isEmpty) return 'No folder';
  final parts = path.split(Platform.pathSeparator).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return path;
  final take = depth.clamp(1, parts.length);
  return parts.skip(parts.length - take).join('/');
}

class _FolderPill extends StatelessWidget {
  const _FolderPill({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.textMuted.withValues(alpha: 0.9),
          letterSpacing: 0.2,
        );
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface2.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.borderSoft),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_rounded, size: 14),
              const SizedBox(width: 6),
              Text(label, style: style),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: colors.accent.withValues(alpha: 0.95),
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.accent.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(label, style: style),
      ),
    );
  }
}

class _TextMetrics {
  const _TextMetrics({required this.words, required this.characters});

  final int words;
  final int characters;

  factory _TextMetrics.fromText(String text) {
    final trimmed = text.trim();
    final words = trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
    return _TextMetrics(words: words, characters: text.characters.length);
  }
}

class _ParsedDocument {
  const _ParsedDocument({
    required this.body,
    required this.meta,
    required this.tags,
  });

  final String body;
  final Map<String, String> meta;
  final List<String> tags;
}

class _WeatherAddResult {
  const _WeatherAddResult({
    required this.zip,
    required this.label,
  });

  final String zip;
  final String label;
}

class _NewIntent extends Intent {
  const _NewIntent();
}

class _OpenIntent extends Intent {
  const _OpenIntent();
}

class _SaveIntent extends Intent {
  const _SaveIntent();
}

class _SaveAsIntent extends Intent {
  const _SaveAsIntent();
}

class _QuitIntent extends Intent {
  const _QuitIntent();
}

enum _QuitChoice { cancel, discard, save }

class _IncreaseFontIntent extends Intent {
  const _IncreaseFontIntent();
}

class _DecreaseFontIntent extends Intent {
  const _DecreaseFontIntent();
}

class _ResetFormattingIntent extends Intent {
  const _ResetFormattingIntent();
}

class _ToggleBoldIntent extends Intent {
  const _ToggleBoldIntent();
}

class _ToggleItalicIntent extends Intent {
  const _ToggleItalicIntent();
}

class _InsertTabIntent extends Intent {
  const _InsertTabIntent();
}

class _MetaField extends StatelessWidget {
  const _MetaField({
    required this.label,
    required this.initialValue,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String initialValue;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        initialValue: initialValue,
        enabled: enabled,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: colors.surface.withValues(alpha: 0.5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.borderSoft),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.border),
          ),
        ),
        onChanged: onChanged,
      ),
    );
  }
}

class _MetaSelectField extends StatelessWidget {
  const _MetaSelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: colors.surface.withValues(alpha: 0.5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.borderSoft),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: colors.border),
          ),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            items: [
              for (final option in options)
                DropdownMenuItem<String>(
                  value: option,
                  child: Text(option),
                ),
            ],
            onChanged: (next) {
              if (next != null) onChanged(next);
            },
          ),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return Chip(
      label: Text(label),
      deleteIcon: const Icon(Icons.close_rounded, size: 16),
      onDeleted: onRemove,
      backgroundColor: colors.surface2.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.borderSoft),
      ),
    );
  }
}

class _TagInputChip extends StatelessWidget {
  const _TagInputChip({
    required this.controller,
    required this.onAdd,
  });

  final TextEditingController controller;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return SizedBox(
      width: 140,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          hintText: 'Add tag',
          suffixIcon: IconButton(
            icon: const Icon(Icons.add_rounded, size: 18),
            onPressed: onAdd,
          ),
          filled: true,
          fillColor: colors.surface2.withValues(alpha: 0.3),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: colors.borderSoft),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: colors.borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: colors.border),
          ),
        ),
        onSubmitted: (_) => onAdd(),
      ),
    );
  }
}

class _BrowseDrawer extends StatelessWidget {
  const _BrowseDrawer({
    required this.open,
    required this.width,
    required this.writingFolder,
    required this.loading,
    required this.nodes,
    required this.expandedDirs,
    required this.childrenCache,
    required this.onToggleDir,
    required this.onOpenFile,
    required this.onDeleteFile,
    required this.onRefresh,
    required this.onClose,
    required this.onChangeFolder,
  });

  final bool open;
  final double width;
  final String writingFolder;
  final bool loading;
  final List<_FileNode> nodes;
  final Set<String> expandedDirs;
  final Map<String, List<_FileNode>> childrenCache;
  final ValueChanged<String> onToggleDir;
  final ValueChanged<String> onOpenFile;
  final ValueChanged<String> onDeleteFile;
  final VoidCallback onRefresh;
  final VoidCallback onClose;
  final VoidCallback onChangeFolder;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      left: open ? 0 : -width,
      top: 0,
      bottom: 0,
      width: width,
      child: Material(
        color: colors.surface2.withValues(alpha: 0.96),
        child: SafeArea(
          right: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
                child: Row(
                  children: [
                    Text('Browse', style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    IconButton(
                      onPressed: onRefresh,
                      tooltip: 'Refresh',
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                    IconButton(
                      onPressed: onChangeFolder,
                      tooltip: 'Change folder',
                      icon: const Icon(Icons.folder_rounded, size: 18),
                    ),
                    IconButton(
                      onPressed: onClose,
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    const Icon(Icons.folder_open_rounded, size: 14),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        writingFolder.isEmpty
                            ? 'No folder set'
                            : _folderTagStatic(writingFolder, 3),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: loading
                    ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                    : _FileTree(
                        nodes: nodes,
                        expandedDirs: expandedDirs,
                        childrenCache: childrenCache,
                        onToggleDir: onToggleDir,
                        onOpenFile: onOpenFile,
                        onDeleteFile: onDeleteFile,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileTree extends StatelessWidget {
  const _FileTree({
    required this.nodes,
    required this.expandedDirs,
    required this.childrenCache,
    required this.onToggleDir,
    required this.onOpenFile,
    required this.onDeleteFile,
  });

  final List<_FileNode> nodes;
  final Set<String> expandedDirs;
  final Map<String, List<_FileNode>> childrenCache;
  final ValueChanged<String> onToggleDir;
  final ValueChanged<String> onOpenFile;
  final ValueChanged<String> onDeleteFile;

  @override
  Widget build(BuildContext context) {
    if (nodes.isEmpty) {
      return const Center(child: Text('No files yet.'));
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [for (final node in nodes) _FileNodeTile(
        node: node,
        depth: 0,
        expandedDirs: expandedDirs,
        childrenCache: childrenCache,
        onToggleDir: onToggleDir,
        onOpenFile: onOpenFile,
        onDeleteFile: onDeleteFile,
      )],
    );
  }
}

class _FileNodeTile extends StatelessWidget {
  const _FileNodeTile({
    required this.node,
    required this.depth,
    required this.expandedDirs,
    required this.childrenCache,
    required this.onToggleDir,
    required this.onOpenFile,
    required this.onDeleteFile,
  });

  final _FileNode node;
  final int depth;
  final Set<String> expandedDirs;
  final Map<String, List<_FileNode>> childrenCache;
  final ValueChanged<String> onToggleDir;
  final ValueChanged<String> onOpenFile;
  final ValueChanged<String> onDeleteFile;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    final isExpanded = expandedDirs.contains(node.path);
    final children = childrenCache[node.path] ?? const [];

    final row = InkWell(
      onTap: node.isDir ? () => onToggleDir(node.path) : () => onOpenFile(node.path),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + depth * 14, 6, 8, 6),
        child: Row(
          children: [
            if (node.isDir)
              AnimatedRotation(
                turns: isExpanded ? 0.25 : 0,
                duration: const Duration(milliseconds: 150),
                child: const Icon(Icons.chevron_right_rounded, size: 16),
              )
            else
              const SizedBox(width: 16),
            const SizedBox(width: 6),
            Icon(
              node.isDir ? Icons.folder_rounded : Icons.description_rounded,
              size: 16,
              color: node.isDir ? colors.accent.withValues(alpha: 0.75) : colors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: node.title?.isNotEmpty == true ? node.title! : node.name,
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.textMuted.withValues(alpha: 0.92),
                      ),
                ),
              ),
            ),
            if (!node.isDir)
              IconButton(
                onPressed: () => onDeleteFile(node.path),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                tooltip: 'Delete',
                splashRadius: 14,
              ),
          ],
        ),
      ),
    );

    if (!node.isDir || !isExpanded) {
      return row;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        for (final child in children)
          _FileNodeTile(
            node: child,
            depth: depth + 1,
            expandedDirs: expandedDirs,
            childrenCache: childrenCache,
            onToggleDir: onToggleDir,
            onOpenFile: onOpenFile,
            onDeleteFile: onDeleteFile,
          ),
      ],
    );
  }
}

class _FileNode {
  const _FileNode({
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
