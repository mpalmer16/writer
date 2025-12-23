import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor_browser.dart';
import 'editor_confirm.dart';
import 'editor_config.dart';
import 'editor_document.dart';
import 'editor_file_service.dart';
import 'editor_storage.dart';
import 'zen_text_controller.dart';
import '../weather/weather_service.dart';
import '../weather/weather_controller.dart';
import '../zen/noise_overlay.dart';
import '../zen/zen_theme.dart';

part 'editor_screen_widgets.dart';
part 'editor_screen_dialogs.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.themeIndex,
    required this.onThemeSelected,
    required this.themeOptions,
    required this.themeNames,
  });

  final int themeIndex;
  final ValueChanged<int> onThemeSelected;
  final List<ZenThemeColors> themeOptions;
  final List<String> themeNames;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with SingleTickerProviderStateMixin {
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
  final ValueNotifier<TextMetrics> _metricsNotifier =
      ValueNotifier(const TextMetrics(words: 0, characters: 0));

  Timer? _topChromeHideTimer;
  Timer? _bottomChromeHideTimer;
  Timer? _typingIdleTimer;
  Timer? _inkTimer;
  Timer? _clockTimer;
  bool _topChromeVisible = false;
  bool _bottomChromeVisible = false;
  bool _topChromePinned = false;
  bool _bottomChromePinned = false;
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
  String _fontFamily = _fontChoices[0];
  double _listMaxWidth = 0;

  static const List<String> _fontChoices = [
    'Palatino',
    'Helvetica Neue',
    'Menlo',
    'Georgia',
  ];

  final _configStore = const EditorConfigStore();
  final _fileService = const EditorFileService();
  late final WeatherController _weatherController;
  bool _weatherMenuOpen = false;
  bool _ambientShiftEnabled = true;
  bool _isTyping = false;
  String _lastInkText = '';
  String _clockLabel = '';
  AnimationController? _ambientController;

  String? _filePath;
  bool _dirty = false;
  bool _suppressDirty = false;
  String _lastSavedContent = '';
  bool _startupPromptShown = false;
  bool _startupBlocking = true;
  String _writingFolder = '';
  List<String> _recentFiles = [];
  final Map<String, String> _recentTitleCache = {};
  bool _loadingTree = false;
  List<FileNode> _rootNodes = [];
  final Map<String, List<FileNode>> _childrenCache = {};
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
    _lastInkText = _controller.text;
    _editorFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    );
    if (_ambientShiftEnabled) {
      _ambientController?.repeat(reverse: true);
    } else {
      _ambientController?.value = 0.5;
    }
    _weatherController = WeatherController(service: WeatherService());
    _weatherController.addListener(() {
      if (mounted) setState(() {});
    });
    _updateClock();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) => _updateClock());
    _recomputeMetrics();
    _resetMetadata();
    _loadConfig();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_startupBlocking) _editorFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _metricsDebounce?.cancel();
    _topChromeHideTimer?.cancel();
    _bottomChromeHideTimer?.cancel();
    _typingIdleTimer?.cancel();
    _inkTimer?.cancel();
    _clockTimer?.cancel();
    _ambientController?.dispose();
    _controller.dispose();
    _editorFocus.unfocus();
    _editorFocus.dispose();
    _metricsNotifier.dispose();
    _weatherController.dispose();
    super.dispose();
  }

  @override
  void deactivate() {
    if (_editorFocus.hasFocus) {
      _editorFocus.unfocus();
    }
    super.deactivate();
  }

  void _onTextChanged() {
    if (_suppressDirty) return;
    final text = _controller.text;
    final hasUnsaved = _hasUnsavedChanges(text: text);
    if (_dirty != hasUnsaved) {
      setState(() => _dirty = hasUnsaved);
    }
    if (_ambientShiftEnabled) {
      _handleTypingActivity();
      _registerInkChange(text);
    } else {
      _lastInkText = text;
    }
    _metricsDebounce?.cancel();
    _metricsDebounce = Timer(const Duration(milliseconds: 120), _recomputeMetrics);
  }

  void _handleTypingActivity() {
    if (!_isTyping) {
      setState(() => _isTyping = true);
    }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(milliseconds: 1100), () {
      if (!mounted) return;
      setState(() => _isTyping = false);
    });
  }

  void _registerInkChange(String nextText) {
    final prev = _lastInkText;
    if (prev == nextText) return;
    if (nextText.length > prev.length) {
      final prefix = _commonPrefixLength(prev, nextText);
      final suffix = _commonSuffixLength(prev, nextText, prefix);
      final inserted = nextText.length - prev.length;
      if (inserted > 0 && prefix + suffix + inserted <= nextText.length) {
        _controller.registerInkRange(prefix, inserted);
        _startInkTimer();
      }
    }
    _lastInkText = nextText;
  }

  void _startInkTimer() {
    if (_inkTimer?.isActive == true) return;
    _inkTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final active = _controller.tickInkRanges();
      if (active) {
        _controller.notifyListeners();
      } else {
        _inkTimer?.cancel();
        _inkTimer = null;
      }
    });
  }

  int _commonPrefixLength(String a, String b) {
    final max = a.length < b.length ? a.length : b.length;
    var i = 0;
    while (i < max && a.codeUnitAt(i) == b.codeUnitAt(i)) {
      i++;
    }
    return i;
  }

  int _commonSuffixLength(String a, String b, int prefix) {
    final aLen = a.length;
    final bLen = b.length;
    final max = aLen < bLen ? aLen : bLen;
    var count = 0;
    while (count < max - prefix) {
      final aIndex = aLen - 1 - count;
      final bIndex = bLen - 1 - count;
      if (a.codeUnitAt(aIndex) != b.codeUnitAt(bIndex)) break;
      count++;
    }
    return count;
  }

  void _recomputeMetrics() {
    final text = _controller.text;
    final next = TextMetrics.fromText(text);
    final current = _metricsNotifier.value;
    if (next.words != current.words || next.characters != current.characters) {
      _metricsNotifier.value = next;
    }
    _syncTitleFromBody();
  }

  Future<void> _loadConfig() async {
    final config = await _configStore.load();
    if (mounted) {
      setState(() {
        _writingFolder = config.writingFolder.isNotEmpty
            ? config.writingFolder
            : _configStore.defaultDocumentsPath('');
        _recentFiles = config.recentFiles;
      });
    }
    await _refreshRecentTitles(limit: 5);
    if (config.themeIndex >= 0 && config.themeIndex < widget.themeOptions.length) {
      widget.onThemeSelected(config.themeIndex);
    }
    _weatherController.updateFromConfig(
      locations: config.weatherLocations,
      selectedId: config.weatherSelectedId,
    );

    if (_writingFolder.isEmpty) {
      _writingFolder = _configStore.defaultWritingFolder();
    }

    _maybeShowStartupChooser();
    await _loadRootNodes();
    await _refreshWeather(initial: true);
  }

  Future<void> _saveConfig() async {
    await _configStore.save(
      EditorConfig(
        writingFolder: _writingFolder,
        recentFiles: _recentFiles,
        weatherLocations: _weatherController.locations,
        weatherSelectedId: _weatherController.selectedId,
        themeIndex: widget.themeIndex,
      ),
    );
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
    await _showStartupChooser(skipConfirm: true);
  }

  Future<void> _newDocumentWithType(String type, {bool skipConfirm = false}) async {
    if (!skipConfirm && !await _confirmLoseUnsavedChangesIfNeeded()) return;
    setState(() {
      _filePath = null;
      _dirty = false;
    });
    _suppressDirty = true;
    _controller.text = '';
    _suppressDirty = false;
    _lastSavedContent = '';
    _resetMetadataWithType(type);
    _recomputeMetrics();
    _editorFocus.requestFocus();
  }

  Future<void> _openDocumentAtPath(String path, {bool skipConfirm = false}) async {
    if (!skipConfirm && !await _confirmLoseUnsavedChangesIfNeeded()) return;
    try {
      final result = await _fileService.openDocument(
        path,
        knownMetaKeys: _knownMetaKeys,
        metaTypeKey: _metaTypeKey,
      );
      setState(() {
        _filePath = result.path;
        _dirty = false;
      });
      _suppressDirty = true;
      _controller.text = result.document.body;
      _suppressDirty = false;
      _lastSavedContent = result.document.body;
      _applyParsedMetadata(result.document);
      _recomputeMetrics();
      _editorFocus.requestFocus();
      _addRecent(result.path);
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
      await _fileService.deleteDocument(path);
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
      _recentFiles = removeRecentFile(_recentFiles, path);
      _recentTitleCache.remove(path);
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

  Future<void> _tileLeftWindow() async {
    try {
      await _windowChannel.invokeMethod('tileLeft');
    } catch (e) {
      _showToast('Could not tile the window. ${e.runtimeType}');
    }
  }

  Future<void> _tileRightWindow() async {
    try {
      await _windowChannel.invokeMethod('tileRight');
    } catch (e) {
      _showToast('Could not tile the window. ${e.runtimeType}');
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
      final normalized = normalizePath(path);
      final body = _controller.text;
      _ensureMetadataDefaults(body);
      final normalizedPath = await _fileService.saveDocument(
        path: normalized,
        body: body,
        isList: _isList,
        meta: _meta,
        tags: _tags,
      );
      setState(() {
        _filePath = normalizedPath;
        _dirty = false;
      });
      _lastSavedContent = body;
      _addRecent(normalizedPath);
      await _loadRootNodes();
      _showToast('Saved “$_displayName”.');
    } catch (e) {
      _showToast('Could not save that file. ${e.runtimeType}');
    }
  }

  Future<void> _quitApp() async {
    if (_hasUnsavedChanges()) {
      final choice = await confirmQuit(context: context, displayName: _displayName);
      if (choice == null || choice == QuitChoice.cancel) return;
      if (choice == QuitChoice.save) {
        await _saveDocument(saveAs: false);
        if (_dirty) return;
      }
    }

    exit(0);
  }

  Future<bool> _confirmLoseUnsavedChangesIfNeeded() async {
    if (!_hasUnsavedChanges()) return true;
    return confirmDiscardChanges(context: context, displayName: _displayName);
  }

  bool _hasUnsavedChanges({String? text}) {
    final current = text ?? _controller.text;
    if (_filePath == null || _filePath!.trim().isEmpty) {
      return current.trim().isNotEmpty;
    }
    return current != _lastSavedContent;
  }

  String _defaultOpenPath(String fileName) {
    if (_writingFolder.trim().isEmpty) return _configStore.defaultDocumentsPath(fileName);
    return '$_writingFolder${Platform.pathSeparator}$fileName';
  }

  void _resetMetadata() {
    _resetMetadataWithType('list');
  }

  void _resetMetadataWithType(String type) {
    final date = _currentDateString();
    final normalized = type.trim().toLowerCase();
    setState(() {
      _meta[_metaTypeKey] = normalized.isEmpty ? 'list' : normalized;
      _meta[_metaTitleKey] = '';
      _meta[_metaDateKey] = normalized == 'list' ? date : '';
      _tags = [];
      _titleAuto = normalized == 'list';
    });
  }

  void _maybeShowStartupChooser() {
    if (!mounted || _startupPromptShown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _startupPromptShown) return;
      setState(() {
        _startupPromptShown = true;
        _startupBlocking = true;
      });
      _showStartupChooser();
    });
  }

  Future<void> _showStartupChooser({bool skipConfirm = false}) async {
    if (!skipConfirm) {
      final proceed = await _confirmLoseUnsavedChangesIfNeeded();
      if (!proceed) {
        if (mounted) {
          setState(() => _startupBlocking = false);
          _editorFocus.requestFocus();
        }
        return;
      }
    }
    if (!mounted) return;
    final colors = _colors;
    await _refreshRecentTitles(limit: 5);
    final recentEntries = _recentEntries.take(5).toList();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: colors.surface2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Start'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () async {
                          Navigator.of(context).pop();
                          await _newDocumentWithType('list', skipConfirm: true);
                        },
                        child: const Text('New list'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () async {
                          Navigator.of(context).pop();
                          await _newDocumentWithType('text', skipConfirm: true);
                        },
                        child: const Text('New text'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await _openDocument();
                  },
                  child: const Text('Open…'),
                ),
                if (recentEntries.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Recent',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final entry in recentEntries)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry.displayName),
                      subtitle: Text(
                        entry.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () async {
                        Navigator.of(context).pop();
                        await _openDocumentAtPath(entry.path, skipConfirm: true);
                      },
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    setState(() => _startupBlocking = false);
    _editorFocus.requestFocus();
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
      final derived = deriveTitle(body);
      _meta[_metaTitleKey] = derived.isEmpty ? 'Untitled' : derived;
    }
  }

  void _syncTitleFromBody() {
    if (!_titleAuto) return;
    if (!_isList) return;
    final derived = deriveTitle(_controller.text);
    if (derived.isEmpty) return;
    if (_meta[_metaTitleKey] == derived) return;
    setState(() => _meta[_metaTitleKey] = derived);
  }

  String _currentDateString() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  String _suggestFileName() {
    if (!_isList) {
      return 'untitled.txt';
    }
    final date = (_meta[_metaDateKey] ?? '').trim();
    final base = (date.isEmpty || date.toLowerCase() == 'unknown') ? 'undated' : date;
    final title = (_meta[_metaTitleKey] ?? '').trim().isEmpty
        ? deriveTitle(_controller.text)
        : _meta[_metaTitleKey]!;
    final slug = slugFromTitle(title);
    return '${base}__$slug.md';
  }

  void _applyParsedMetadata(ParsedDocument parsed) {
    setState(() {
      for (final entry in parsed.meta.entries) {
        _meta[entry.key] = entry.value;
      }
      _tags = parsed.tags;
      _titleAuto = (_meta[_metaTitleKey] ?? '').trim().isEmpty;
      if (_titleAuto && _isList) {
        _meta[_metaTitleKey] = deriveTitle(parsed.body);
      }
    });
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
    final normalized = normalizePath(create ? path.replaceAll('::create', '').trim() : path.trim());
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
    setState(() {
      _recentFiles = addRecentFile(_recentFiles, path);
    });
    _refreshRecentTitles();
    _saveConfig();
  }

  Future<void> _refreshRecentTitles({int? limit}) async {
    final targets = limit == null ? _recentFiles : _recentFiles.take(limit);
    var changed = false;
    for (final path in targets) {
      if (_recentTitleCache.containsKey(path)) continue;
      final title = await extractListTitle(path);
      if (title != null && title.trim().isNotEmpty) {
        _recentTitleCache[path] = title.trim();
        changed = true;
      }
    }
    final recentSet = _recentFiles.toSet();
    final stale = _recentTitleCache.keys.where((path) => !recentSet.contains(path)).toList();
    for (final path in stale) {
      _recentTitleCache.remove(path);
      changed = true;
    }
    if (changed && mounted) {
      setState(() {});
    }
  }

  List<_RecentEntry> get _recentEntries {
    return _recentFiles.map((path) {
      final title = _recentTitleCache[path];
      final displayName = (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : path.split(Platform.pathSeparator).last;
      return _RecentEntry(path: path, displayName: displayName);
    }).toList();
  }

  Future<void> _loadRootNodes() async {
    setState(() => _loadingTree = true);
    final nodes = await loadFolderNodes(_writingFolder);
    if (!mounted) return;
    setState(() {
      _rootNodes = nodes;
      _loadingTree = false;
    });
  }

  Future<void> _toggleDir(String path) async {
    if (_expandedDirs.contains(path)) {
      setState(() => _expandedDirs.remove(path));
      return;
    }
    setState(() => _expandedDirs.add(path));
    if (_childrenCache.containsKey(path)) return;
    final children = await listDirectory(path);
    if (!mounted) return;
    setState(() => _childrenCache[path] = children);
  }

  String _folderLabel(String path) => folderTag(path, 1);

  void _showToast(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refreshWeather({bool initial = false}) async {
    await _weatherController.refresh(
      initial: initial,
      onError: (e) => _showToast('Could not refresh weather. ${e.runtimeType}'),
    );
    await _saveConfig();
  }

  Future<void> _setWeatherLocation(WeatherLocation location) async {
    _weatherController.selectLocation(location);
    await _saveConfig();
    await _refreshWeather();
  }

  Future<void> _promptAddWeatherLocation() async {
    final result = await showDialog<_WeatherAddResult>(
      context: context,
      builder: (context) => const _WeatherLocationDialog(),
    );

    if (result == null) return;
    final zip = result.zip.trim();
    if (zip.isEmpty) return;
    try {
      await _weatherController.addLocationFromZip(zip, label: result.label);
      await _saveConfig();
      await _refreshWeather();
    } catch (e) {
      if (mounted) {
        _showToast('Could not add that location. ${e.runtimeType}');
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

  void _onThemeSelected(int index) {
    widget.onThemeSelected(index);
    _saveThemeIndex(index);
  }

  Future<void> _saveThemeIndex(int index) async {
    await _configStore.save(
      EditorConfig(
        writingFolder: _writingFolder,
        recentFiles: _recentFiles,
        weatherLocations: _weatherController.locations,
        weatherSelectedId: _weatherController.selectedId,
        themeIndex: index,
      ),
    );
  }

  void _toggleBold() => _applyOrToggleMarker('**', isTypingOn: _typingBold, setTyping: (v) => _typingBold = v);
  void _toggleItalic() => _applyOrToggleMarker('*', isTypingOn: _typingItalic, setTyping: (v) => _typingItalic = v);
  void _toggleAmbientShift() {
    setState(() {
      _ambientShiftEnabled = !_ambientShiftEnabled;
      if (!_ambientShiftEnabled) {
        _isTyping = false;
      }
    });
    if (_ambientShiftEnabled) {
      _ambientController?.repeat(reverse: true);
    } else {
      _ambientController?.stop();
      _ambientController?.value = 0.5;
      _typingIdleTimer?.cancel();
      _inkTimer?.cancel();
    }
  }

  Animation<double> get _ambientAnimation =>
      _ambientController ?? kAlwaysCompleteAnimation;

  void _updateClock() {
    final now = DateTime.now();
    var hour = now.hour % 12;
    if (hour == 0) hour = 12;
    final minutes = now.minute.toString().padLeft(2, '0');
    final next = '$hour:$minutes';
    if (next != _clockLabel && mounted) {
      setState(() => _clockLabel = next);
    }
  }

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
    if (_topChromeVisible || _topChromePinned) return;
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
    _ensureMetadataDefaults(_controller.text);
    _syncTitleFromBody();
    final types = ['list', 'text'];
    final result = await showDialog<_MetadataDialogResult>(
      context: context,
      builder: (context) {
        return _MetadataDialog(
          initialMeta: Map<String, String>.from(_meta),
          initialTags: List<String>.from(_tags),
          types: types,
          typeKey: _metaTypeKey,
          titleKey: _metaTitleKey,
          dateKey: _metaDateKey,
        );
      },
    );

    if (!mounted || result == null || !result.changed) return;

    setState(() {
      _meta
        ..clear()
        ..addAll(result.meta);
      _tags = result.tags;
      _titleAuto = result.meta[_metaTitleKey]?.trim().isEmpty ?? true;
    });
  }

  void _scheduleHideTopChrome() {
    _topChromeHideTimer?.cancel();
    if (_topChromePinned) return;
    if (_lineHeightMenuOpen || _fontSizeMenuOpen) return;
    _topChromeHideTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      setState(() => _topChromeVisible = false);
    });
  }

  void _showBottomChrome() {
    _bottomChromeHideTimer?.cancel();
    if (_bottomChromeVisible || _bottomChromePinned) return;
    setState(() => _bottomChromeVisible = true);
  }

  void _scheduleHideBottomChrome() {
    _bottomChromeHideTimer?.cancel();
    if (_bottomChromePinned) return;
    if (_themeMenuOpen || _weatherMenuOpen) return;
    _bottomChromeHideTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      setState(() => _bottomChromeVisible = false);
    });
  }

  void _toggleTopPinned() {
    setState(() {
      _topChromePinned = !_topChromePinned;
      if (_topChromePinned) {
        _topChromeVisible = true;
      }
    });
    if (_topChromePinned) {
      _topChromeHideTimer?.cancel();
    }
  }

  void _toggleBottomPinned() {
    setState(() {
      _bottomChromePinned = !_bottomChromePinned;
      if (_bottomChromePinned) {
        _bottomChromeVisible = true;
      }
    });
    if (_bottomChromePinned) {
      _bottomChromeHideTimer?.cancel();
    }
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
      color: colors.text.withValues(alpha: 0.93),
      fontSize: _fontSize,
      height: _lineHeight,
      fontWeight: FontWeight.w400,
      fontStyle: FontStyle.normal,
      fontFamily: _fontFamily,
      letterSpacing: 0.2,
    );
    final cursorHeight = _fontSize * 1.05;

    return Shortcuts(
      shortcuts: shortcuts,
      child: Actions(
        actions: actions,
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: _ZenBackdrop(enabled: _ambientShiftEnabled)),
              AnimatedBuilder(
                animation: _ambientAnimation,
                builder: (context, _) {
                  final t = _ambientAnimation.value;
                  final wave = 0.5 + 0.5 * math.sin(t * math.pi * 2);
                  final opacity = _ambientShiftEnabled ? 0.05 + (0.03 * wave) : 0.06;
                  return RepaintBoundary(child: NoiseOverlay(opacity: opacity, density: 1.0));
                },
              ),
              const RepaintBoundary(child: _VignetteOverlay()),
              RepaintBoundary(
                child: _FocusDimmingOverlay(active: _ambientShiftEnabled && _isTyping),
              ),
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
                    const chromeInset = 56.0;
                    final topInset = constraints.maxHeight * 0.09;
                    final contentTop = (topInset < 60 ? 60.0 : topInset) +
                        (_topChromePinned ? chromeInset : 0);
                    final bottomInset = 22.0 + (_bottomChromePinned ? chromeInset : 0.0);
                    final editor = Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        child: RepaintBoundary(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(72, contentTop, 72, bottomInset),
                            child: AnimatedBuilder(
                              animation: _ambientAnimation,
                              builder: (context, _) {
                                final t = _ambientAnimation.value;
                                final wave = 0.5 + 0.5 * math.sin(t * math.pi * 2);
                                final cursorColor = _ambientShiftEnabled
                                    ? Color.lerp(
                                        colors.cursor,
                                        colors.accent,
                                        0.12 * wave,
                                      )!
                                    : colors.cursor;
                                return TextField(
                                  controller: _controller,
                                  focusNode: _editorFocus,
                                  maxLines: null,
                                  expands: true,
                                  keyboardType: TextInputType.multiline,
                                  textAlignVertical: TextAlignVertical.top,
                                  strutStyle: StrutStyle(
                                    fontSize: _fontSize,
                                    height: _lineHeight,
                                    forceStrutHeight: true,
                                  ),
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                  ),
                                  style: editorStyle,
                                  cursorWidth: 1.6,
                                  cursorHeight: cursorHeight,
                                  cursorColor: cursorColor,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                    return Visibility(
                      visible: !_startupBlocking,
                      maintainState: true,
                      maintainAnimation: true,
                      child: IgnorePointer(
                        ignoring: _startupBlocking,
                        child: editor,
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
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        opacity: _ambientShiftEnabled && _isTyping ? 0.6 : 1,
                        child: _HoverReveal(
                          visible: _topChromeVisible || _topChromePinned,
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
                      ),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        opacity: _ambientShiftEnabled && _isTyping ? 0.6 : 1,
                        child: _HoverReveal(
                          visible: _topChromeVisible || _topChromePinned,
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: _TopMenuPill(
                              onNew: _newDocument,
                              onOpen: _openDocument,
                              onSave: () => _saveDocument(saveAs: false),
                              onSaveAs: () => _saveDocument(saveAs: true),
                              onMaximize: _maximizeWindow,
                              onTileLeft: _tileLeftWindow,
                              onTileRight: _tileRightWindow,
                              onRestore: _restoreWindow,
                              onToggleBrowser: () => setState(() => _browserOpen = !_browserOpen),
                              recentEntries: _recentEntries,
                              onOpenRecent: _openDocumentAtPath,
                              onEditMetadata: _editMetadata,
                              onQuit: _quitApp,
                              pinned: _topChromePinned,
                              onTogglePinned: _toggleTopPinned,
                            ),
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
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    opacity: _ambientShiftEnabled && _isTyping ? 0.6 : 1,
                    child: _HoverReveal(
                      visible: _bottomChromeVisible || _bottomChromePinned,
                      alignment: Alignment.bottomCenter,
                      fromOffset: const Offset(0, 0.12),
                      child: _BottomPill(
                        child: ValueListenableBuilder<TextMetrics>(
                          valueListenable: _metricsNotifier,
                          builder: (context, metrics, _) {
                            return _StatusBar(
                              words: metrics.words,
                              characters: metrics.characters,
                              dirty: _dirty,
                              fileName: _displayName,
                              ambientEnabled: _ambientShiftEnabled,
                              onToggleAmbient: _toggleAmbientShift,
                              pinned: _bottomChromePinned,
                              onTogglePinned: _toggleBottomPinned,
                              themeIndex: widget.themeIndex,
                              themeOptions: widget.themeOptions,
                              themeNames: widget.themeNames,
                              onThemeSelected: _onThemeSelected,
                              onThemeMenuOpen: _onThemeMenuOpen,
                              onThemeMenuClosed: _onThemeMenuClosed,
                              weather: _weatherController.weather,
                              weatherLoading: _weatherController.loading,
                              weatherLocations: _weatherController.locations,
                              selectedWeatherId: _weatherController.selectedId,
                              clockLabel: _clockLabel,
                              onWeatherSelected: _setWeatherLocation,
                              onWeatherRefresh: _refreshWeather,
                              onWeatherAdd: _promptAddWeatherLocation,
                              onWeatherMenuOpen: _onWeatherMenuOpen,
                              onWeatherMenuClosed: _onWeatherMenuClosed,
                              writingFolder: _writingFolder,
                              onChangeFolder: _setWritingFolder,
                              fileType: _fileType,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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

class _RecentEntry {
  const _RecentEntry({required this.path, required this.displayName});

  final String path;
  final String displayName;
}
