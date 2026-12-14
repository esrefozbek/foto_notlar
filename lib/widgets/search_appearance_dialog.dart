import 'package:google_fonts/google_fonts_lite.dart';
import 'package:material_ui/material_ui.dart';

import 'mat_transparent.dart';
import 'word_color_picker_dialog.dart';

typedef SearchAppearanceChoice = ({String fontFamily, int? colorValue});

class SearchAppearanceDialog extends StatefulWidget {
  const SearchAppearanceDialog({
    super.key,
    required this.initialFontFamily,
    required this.initialColorValue,
  });

  final String initialFontFamily;
  final int? initialColorValue;

  @override
  State<SearchAppearanceDialog> createState() => _SearchAppearanceDialogState();
}

class _SearchAppearanceDialogState extends State<SearchAppearanceDialog> {
  late String _fontFamily = widget.initialFontFamily;
  late int? _colorValue = widget.initialColorValue;
  final TextEditingController _searchController = TextEditingController();

  List<String> get _fontFamilies {
    final query = _searchController.text.trim().toLowerCase();
    final families = GoogleFontsLite.fontsMap.keys.toList()..sort();
    return [
      if ('varsayılan'.contains(query)) 'default',
      ...families.where((family) => family.toLowerCase().contains(query)),
    ];
  }

  Future<void> _chooseColor() async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => WordColorPickerDialog(
        selectedColor:
            _colorValue ?? Theme.of(context).colorScheme.onSurface.toARGB32(),
        allowDefault: true,
      ),
    );
    if (picked == null) return;
    setState(() => _colorValue = picked == -1 ? null : picked);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = _colorValue == null
        ? colorScheme.onSurface
        : Color(_colorValue!);
    final families = _fontFamilies;
    final glassBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(
        color: colorScheme.outlineVariant.withValues(alpha: 0.42),
      ),
    );
    final focusedGlassBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(
        color: colorScheme.primary.withValues(alpha: 0.78),
        width: 1.4,
      ),
    );
    return MatTransparentAlertDialog(
      title: const Text('Arama görünümü'),
      content: SizedBox(
        width: 420,
        height: 500,
        child: Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Metin rengi'),
              subtitle: Text(
                _colorValue == null
                    ? 'Varsayılan'
                    : '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
              ),
              trailing: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              onTap: _chooseColor,
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Örnek arama yazısı',
                style: _fontFamily == 'default'
                    ? TextStyle(color: color)
                    : GoogleFontsLite.getFont(_fontFamily, color: color),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Fontlarda ara',
                isDense: true,
                filled: true,
                fillColor: colorScheme.surface.withValues(alpha: 0.28),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: glassBorder,
                enabledBorder: glassBorder,
                focusedBorder: focusedGlassBorder,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                itemCount: families.length,
                itemBuilder: (context, index) {
                  final family = families[index];
                  final isDefault = family == 'default';
                  final label = isDefault ? 'Varsayılan' : family;
                  return ListTile(
                    dense: true,
                    title: Text(
                      label,
                      style: isDefault
                          ? Theme.of(context).textTheme.titleMedium
                          : GoogleFontsLite.getFont(
                              family,
                              textStyle: Theme.of(context)
                                  .textTheme
                                  .titleMedium,
                            ),
                    ),
                    trailing: _fontFamily == family
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: Theme.of(context).colorScheme.primary,
                          )
                        : null,
                    onTap: () => setState(() => _fontFamily = family),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            fontFamily: _fontFamily,
            colorValue: _colorValue,
          )),
          child: const Text('Uygula'),
        ),
      ],
    );
  }
}
