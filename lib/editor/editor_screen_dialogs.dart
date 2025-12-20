part of 'editor_screen.dart';

class _MetadataDialogResult {
  const _MetadataDialogResult({
    required this.meta,
    required this.tags,
    required this.changed,
  });

  final Map<String, String> meta;
  final List<String> tags;
  final bool changed;
}

class _MetadataDialog extends StatefulWidget {
  const _MetadataDialog({
    required this.initialMeta,
    required this.initialTags,
    required this.types,
    required this.typeKey,
    required this.titleKey,
    required this.dateKey,
  });

  final Map<String, String> initialMeta;
  final List<String> initialTags;
  final List<String> types;
  final String typeKey;
  final String titleKey;
  final String dateKey;

  @override
  State<_MetadataDialog> createState() => _MetadataDialogState();
}

class _MetadataDialogState extends State<_MetadataDialog> {
  late Map<String, String> _meta;
  late List<String> _tags;
  late String _typeValue;
  late String _titleValue;
  late String _dateValue;
  bool _changed = false;
  final TextEditingController _tagController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _meta = Map<String, String>.from(widget.initialMeta);
    _tags = List<String>.from(widget.initialTags);
    _typeValue = _meta[widget.typeKey] ?? '';
    _titleValue = _meta[widget.titleKey] ?? '';
    _dateValue = _meta[widget.dateKey] ?? '';
  }

  @override
  void dispose() {
    _tagController.dispose();
    super.dispose();
  }

  void _markChanged() {
    if (_changed) return;
    setState(() => _changed = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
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
                value: _typeValue.isEmpty ? 'list' : _typeValue,
                options: widget.types,
                onChanged: (value) {
                  setState(() => _typeValue = value);
                  _markChanged();
                },
              ),
              _MetaField(
                label: 'Title',
                initialValue: _titleValue,
                enabled: _typeValue == 'list',
                onChanged: (value) {
                  _titleValue = value;
                  _markChanged();
                },
              ),
              _MetaField(
                label: 'Date',
                initialValue: _dateValue,
                enabled: _typeValue == 'list',
                onChanged: (value) {
                  _dateValue = value;
                  _markChanged();
                },
              ),
              const SizedBox(height: 12),
              Text('Tags', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in _tags)
                    _TagChip(
                      label: tag,
                      onRemove: () {
                        setState(() => _tags.remove(tag));
                        _markChanged();
                      },
                    ),
                  if (_typeValue == 'list')
                    _TagInputChip(
                      controller: _tagController,
                      onAdd: () {
                        final value = _tagController.text.trim();
                        if (value.isEmpty) return;
                        if (!_tags.contains(value)) {
                          setState(() => _tags.add(value));
                          _markChanged();
                        }
                        _tagController.clear();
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
            _meta[widget.typeKey] = _typeValue.trim();
            _meta[widget.titleKey] = _titleValue.trim();
            _meta[widget.dateKey] = _dateValue.trim();
            Navigator.of(context).pop(
              _MetadataDialogResult(meta: _meta, tags: _tags, changed: _changed),
            );
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _WeatherAddResult {
  const _WeatherAddResult({
    required this.zip,
    required this.label,
  });

  final String zip;
  final String label;
}

class _WeatherLocationDialog extends StatefulWidget {
  const _WeatherLocationDialog();

  @override
  State<_WeatherLocationDialog> createState() => _WeatherLocationDialogState();
}

class _WeatherLocationDialogState extends State<_WeatherLocationDialog> {
  final TextEditingController _zipController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();

  @override
  void dispose() {
    _zipController.dispose();
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<ZenThemeColors>() ?? ZenThemeColors.fallback;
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
              controller: _zipController,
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
              controller: _labelController,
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
                zip: _zipController.text,
                label: _labelController.text,
              ),
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
