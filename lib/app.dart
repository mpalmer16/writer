import 'package:flutter/material.dart';

import 'editor/editor_config.dart';
import 'editor/editor_screen.dart';
import 'zen/zen_theme.dart';

class WriterApp extends StatefulWidget {
  const WriterApp({super.key});

  @override
  State<WriterApp> createState() => _WriterAppState();
}

class _WriterAppState extends State<WriterApp> {
  int _themeIndex = 1;
  final _configStore = const EditorConfigStore();

  void _setTheme(int index) {
    if (index < 0 || index >= zenThemes.length) return;
    setState(() => _themeIndex = index);
  }

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final config = await _configStore.load();
    if (!mounted) return;
    final index = config.themeIndex;
    if (index >= 0 && index < zenThemes.length) {
      setState(() => _themeIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = zenThemes[_themeIndex];
    return MaterialApp(
      title: 'Writer',
      debugShowCheckedModeBanner: false,
      theme: buildZenTheme(colors),
      home: EditorScreen(
        themeIndex: _themeIndex,
        onThemeSelected: _setTheme,
        themeOptions: zenThemes,
        themeNames: zenThemeNames,
      ),
    );
  }
}
