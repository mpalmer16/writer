part of 'editor_screen.dart';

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

class _FocusDimmingOverlay extends StatelessWidget {
  const _FocusDimmingOverlay({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        opacity: active ? 1 : 0,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.0, -0.2),
              radius: 1.1,
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ZenBackdrop extends StatelessWidget {
  const _ZenBackdrop({this.enabled});

  final bool? enabled;

  @override
  Widget build(BuildContext context) {
    return _ZenBackdropAnimated(enabled: enabled ?? true);
  }
}

class _ZenBackdropAnimated extends StatefulWidget {
  const _ZenBackdropAnimated({this.enabled});

  final bool? enabled;

  @override
  State<_ZenBackdropAnimated> createState() => _ZenBackdropAnimatedState();
}

class _ZenBackdropAnimatedState extends State<_ZenBackdropAnimated>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _drift;
  late final AnimationController _bandController;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
    );
    _bandController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
    _drift = CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine);
    final enabled = widget.enabled ?? true;
    if (enabled) {
      _controller.repeat(reverse: true);
      _bandController.repeat();
    } else {
      _controller.value = 0.5;
      _bandController.value = 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant _ZenBackdropAnimated oldWidget) {
    super.didUpdateWidget(oldWidget);
    final enabled = widget.enabled ?? true;
    final wasEnabled = oldWidget.enabled ?? true;
    if (wasEnabled == enabled) return;
    if (enabled) {
      _controller.repeat(reverse: true);
      _bandController.repeat();
    } else {
      _controller.stop();
      _controller.value = 0.5;
      _bandController.stop();
      _bandController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _bandController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return AnimatedBuilder(
      animation: Listenable.merge([_drift, _bandController]),
      builder: (context, _) {
        final t = _drift.value;
        final center = Alignment(
          lerpDouble(-0.08, 0.08, t)!,
          lerpDouble(-0.42, -0.28, t)!,
        );
        final glow = Color.lerp(
          colors.background,
          colors.accent.withValues(alpha: 0.12),
          0.4,
        )!;
        final bandT = _bandController.value;
        final bandStrength = math.sin(math.pi * bandT);
        final bandAlpha = bandStrength * bandStrength * 0.12;
        final bandShift = lerpDouble(-1.1, 1.1, bandT)!;

        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.background,
                gradient: RadialGradient(
                  center: center,
                  radius: 1.28,
                  colors: [
                    glow,
                    colors.background,
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(0.0, lerpDouble(-0.2, 0.1, t)!),
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.35),
                  ],
                ),
              ),
            ),
            if ((widget.enabled ?? true) && bandAlpha > 0.001)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(-1.0 + bandShift, -1.0),
                    end: Alignment(1.0 + bandShift, 1.0),
                    colors: [
                      Colors.transparent,
                      colors.accent2.withValues(alpha: bandAlpha),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
          ],
        );
      },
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
    required this.onNew,
    required this.onOpen,
    required this.onSave,
    required this.onSaveAs,
    required this.onMaximize,
    required this.onTileLeft,
    required this.onTileRight,
    required this.onRestore,
    required this.onToggleBrowser,
    required this.recentEntries,
    required this.onOpenRecent,
    required this.onEditMetadata,
    required this.onQuit,
    required this.pinned,
    required this.onTogglePinned,
  });

  final VoidCallback onNew;
  final VoidCallback onOpen;
  final VoidCallback onSave;
  final VoidCallback onSaveAs;
  final VoidCallback onMaximize;
  final VoidCallback onTileLeft;
  final VoidCallback onTileRight;
  final VoidCallback onRestore;
  final VoidCallback onToggleBrowser;
  final List<_RecentEntry> recentEntries;
  final ValueChanged<String> onOpenRecent;
  final VoidCallback onEditMetadata;
  final VoidCallback onQuit;
  final bool pinned;
  final VoidCallback onTogglePinned;

  @override
  Widget build(BuildContext context) {
    return _ChromePill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MenuIconButton(icon: Icons.note_add_rounded, tooltip: 'New (⌘N)', onPressed: onNew),
          _OpenMenuButton(
            recentEntries: recentEntries,
            onOpen: onOpen,
            onOpenRecent: onOpenRecent,
          ),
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
          _MenuIconButton(
            icon: Icons.view_sidebar_rounded,
            tooltip: 'Browse',
            onPressed: onToggleBrowser,
          ),
          _MenuIconButton(
            icon: pinned ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
            tooltip: pinned ? 'Auto-hide menu' : 'Keep menu open',
            onPressed: onTogglePinned,
          ),
          _ExpandMenuButton(
            onMaximize: onMaximize,
            onTileLeft: onTileLeft,
            onTileRight: onTileRight,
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

enum _OpenMenuAction { openDialog }

enum _ExpandMenuAction { full, left, right }

class _OpenMenuButton extends StatelessWidget {
  const _OpenMenuButton({
    required this.recentEntries,
    required this.onOpen,
    required this.onOpenRecent,
  });

  final List<_RecentEntry> recentEntries;
  final VoidCallback onOpen;
  final ValueChanged<String> onOpenRecent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return PopupMenuButton<Object>(
      tooltip: 'Open (⌘O)',
      offset: const Offset(0, 36),
      color: colors.surface2.withValues(alpha: 0.96),
      onSelected: (value) {
        if (value == _OpenMenuAction.openDialog) {
          onOpen();
          return;
        }
        if (value is String) {
          onOpenRecent(value);
        }
      },
      itemBuilder: (context) {
        return [
          const PopupMenuItem<Object>(
            value: _OpenMenuAction.openDialog,
            child: Text('Open…'),
          ),
          if (recentEntries.isNotEmpty) ...[
            const PopupMenuDivider(),
            const PopupMenuItem<Object>(
              enabled: false,
              child: Text('Recent'),
            ),
            for (final entry in recentEntries)
              PopupMenuItem<Object>(
                value: entry.path,
                child: Text(entry.displayName),
              ),
          ],
        ];
      },
      child: const _MenuIconShell(icon: Icons.folder_open_rounded),
    );
  }
}

void _noop() {}

class _MenuIconShell extends StatelessWidget {
  const _MenuIconShell({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: 18, color: colors.textMuted.withValues(alpha: 0.92)),
      ),
    );
  }
}

class _ExpandMenuButton extends StatelessWidget {
  const _ExpandMenuButton({
    required this.onMaximize,
    required this.onTileLeft,
    required this.onTileRight,
  });

  final VoidCallback onMaximize;
  final VoidCallback onTileLeft;
  final VoidCallback onTileRight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
    return PopupMenuButton<_ExpandMenuAction>(
      tooltip: 'Expand',
      offset: const Offset(0, 36),
      color: colors.surface2.withValues(alpha: 0.96),
      onSelected: (value) {
        switch (value) {
          case _ExpandMenuAction.full:
            onMaximize();
            break;
          case _ExpandMenuAction.left:
            onTileLeft();
            break;
          case _ExpandMenuAction.right:
            onTileRight();
            break;
        }
      },
      itemBuilder: (context) {
        return const [
          PopupMenuItem(
            value: _ExpandMenuAction.full,
            child: Text('Fill screen'),
          ),
          PopupMenuItem(
            value: _ExpandMenuAction.left,
            child: Text('Tile left'),
          ),
          PopupMenuItem(
            value: _ExpandMenuAction.right,
            child: Text('Tile right'),
          ),
        ];
      },
      child: const _MenuIconShell(icon: Icons.add_rounded),
    );
  }
}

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
    required this.names,
    required this.onSelected,
    required this.onMenuOpen,
    required this.onMenuClosed,
  });

  final int currentIndex;
  final List<ZenThemeColors> options;
  final List<String> names;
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
              constraints: const BoxConstraints(minWidth: 140, maxWidth: 180),
              items: [
                for (var i = 0; i < options.length; i++)
                  PopupMenuItem<int>(
                    value: i,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    height: 28,
                    child: Row(
                      children: [
                        _ThemeSwatchCircle(
                          colors: options[i],
                          selected: i == currentIndex,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            i < names.length ? names[i] : 'Theme ${i + 1}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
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
    required this.clockLabel,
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
  final String clockLabel;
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
          clockLabel: clockLabel,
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
    required this.clockLabel,
  });

  final IconData icon;
  final bool loading;
  final bool highlight;
  final String clockLabel;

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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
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
            if (clockLabel.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                clockLabel,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: highlight
                          ? colors.text.withValues(alpha: 0.9)
                          : colors.textMuted.withValues(alpha: 0.9),
                      letterSpacing: 0.2,
                    ),
              ),
            ],
          ],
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
        child: Text(option.toStringAsFixed(0)),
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
            Text(value.toStringAsFixed(0), style: style),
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

class _StatusIconButton extends StatelessWidget {
  const _StatusIconButton({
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
      icon: Icon(icon, size: 16),
      color: colors.textMuted.withValues(alpha: 0.92),
      splashRadius: 16,
      style: IconButton.styleFrom(
        backgroundColor: colors.surface2.withValues(alpha: 0.18),
        hoverColor: colors.surface2.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
    required this.dirty,
    required this.fileName,
    required this.ambientEnabled,
    required this.onToggleAmbient,
    required this.pinned,
    required this.onTogglePinned,
    required this.themeIndex,
    required this.themeOptions,
    required this.themeNames,
    required this.onThemeSelected,
    required this.onThemeMenuOpen,
    required this.onThemeMenuClosed,
    required this.weather,
    required this.weatherLoading,
    required this.weatherLocations,
    required this.selectedWeatherId,
    required this.clockLabel,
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
  final bool dirty;
  final String fileName;
  final bool ambientEnabled;
  final VoidCallback onToggleAmbient;
  final bool pinned;
  final VoidCallback onTogglePinned;
  final int themeIndex;
  final List<ZenThemeColors> themeOptions;
  final List<String> themeNames;
  final ValueChanged<int> onThemeSelected;
  final VoidCallback onThemeMenuOpen;
  final VoidCallback onThemeMenuClosed;
  final WeatherSnapshot? weather;
  final bool weatherLoading;
  final List<WeatherLocation> weatherLocations;
  final String? selectedWeatherId;
  final String clockLabel;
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
          clockLabel: clockLabel,
          onSelected: onWeatherSelected,
          onRefresh: () => onWeatherRefresh(),
          onAddLocation: onWeatherAdd,
          onMenuOpen: onWeatherMenuOpen,
          onMenuClosed: onWeatherMenuClosed,
        ),
        const Spacer(),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dirty)
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            if (dirty) const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                fileName,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(width: 10),
        _FolderPill(
          label: folderTag(writingFolder, 1),
          onPressed: onChangeFolder,
        ),
        const SizedBox(width: 8),
        _StatusIconButton(
          icon: pinned ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded,
          tooltip: pinned ? 'Auto-hide menu' : 'Keep menu open',
          onPressed: onTogglePinned,
        ),
        const SizedBox(width: 6),
        _StatusIconButton(
          icon: ambientEnabled ? Icons.blur_on_rounded : Icons.blur_off_rounded,
          tooltip: ambientEnabled ? 'Ambient mode on' : 'Ambient mode off',
          onPressed: onToggleAmbient,
        ),
        const SizedBox(width: 6),
        _ThemeMenuButton(
          currentIndex: themeIndex,
          options: themeOptions,
          names: themeNames,
          onSelected: onThemeSelected,
          onMenuOpen: onThemeMenuOpen,
          onMenuClosed: onThemeMenuClosed,
        ),
      ],
    );
  }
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
  final List<FileNode> nodes;
  final Set<String> expandedDirs;
  final Map<String, List<FileNode>> childrenCache;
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
                            : folderTag(writingFolder, 3),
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

  final List<FileNode> nodes;
  final Set<String> expandedDirs;
  final Map<String, List<FileNode>> childrenCache;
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

  final FileNode node;
  final int depth;
  final Set<String> expandedDirs;
  final Map<String, List<FileNode>> childrenCache;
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
