import 'package:google_fonts/google_fonts_lite.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';

const List<Map<String, String>> _featuredFontOptions = [
  {'key': 'default', 'label': 'Varsayılan', 'sample': 'Aa'},
  {'key': 'serif', 'label': 'Kitap / Serif', 'sample': 'Aa'},
  {'key': 'monospace', 'label': 'Daktilo / Kod', 'sample': 'Aa'},
  {'key': 'cursive', 'label': 'El yazısı', 'sample': 'Aa'},
  {'key': 'rounded', 'label': 'Modern', 'sample': 'Aa'},
  {'key': 'Inter', 'label': 'Inter', 'sample': 'Aa'},
  {'key': 'Roboto', 'label': 'Roboto', 'sample': 'Aa'},
  {'key': 'Open Sans', 'label': 'Open Sans', 'sample': 'Aa'},
  {'key': 'Lato', 'label': 'Lato', 'sample': 'Aa'},
  {'key': 'Nunito', 'label': 'Nunito', 'sample': 'Aa'},
  {'key': 'Poppins', 'label': 'Poppins', 'sample': 'Aa'},
  {'key': 'Montserrat', 'label': 'Montserrat', 'sample': 'Aa'},
  {'key': 'Source Sans 3', 'label': 'Source Sans 3', 'sample': 'Aa'},
  {'key': 'Merriweather', 'label': 'Merriweather', 'sample': 'Aa'},
  {'key': 'Lora', 'label': 'Lora', 'sample': 'Aa'},
  {'key': 'Playfair Display', 'label': 'Playfair Display', 'sample': 'Aa'},
  {'key': 'Roboto Mono', 'label': 'Roboto Mono', 'sample': 'Aa'},
  {'key': 'Dancing Script', 'label': 'Dancing Script', 'sample': 'Aa'},
  {'key': 'Caveat', 'label': 'Caveat', 'sample': 'Aa'},
  {'key': 'Abel', 'label': 'Abel', 'sample': 'Aa'},
  {'key': 'Alegreya', 'label': 'Alegreya', 'sample': 'Aa'},
  {'key': 'Archivo', 'label': 'Archivo', 'sample': 'Aa'},
  {'key': 'Arimo', 'label': 'Arimo', 'sample': 'Aa'},
  {'key': 'Asap', 'label': 'Asap', 'sample': 'Aa'},
  {'key': 'Assistant', 'label': 'Assistant', 'sample': 'Aa'},
  {'key': 'Barlow', 'label': 'Barlow', 'sample': 'Aa'},
  {'key': 'Bebas Neue', 'label': 'Bebas Neue', 'sample': 'Aa'},
  {'key': 'Bitter', 'label': 'Bitter', 'sample': 'Aa'},
  {'key': 'Cabin', 'label': 'Cabin', 'sample': 'Aa'},
  {'key': 'Comfortaa', 'label': 'Comfortaa', 'sample': 'Aa'},
  {'key': 'Crimson Text', 'label': 'Crimson Text', 'sample': 'Aa'},
  {'key': 'DM Sans', 'label': 'DM Sans', 'sample': 'Aa'},
  {'key': 'DM Serif Display', 'label': 'DM Serif Display', 'sample': 'Aa'},
  {'key': 'Fira Code', 'label': 'Fira Code', 'sample': 'Aa'},
  {'key': 'Fira Sans', 'label': 'Fira Sans', 'sample': 'Aa'},
  {'key': 'IBM Plex Mono', 'label': 'IBM Plex Mono', 'sample': 'Aa'},
  {'key': 'IBM Plex Sans', 'label': 'IBM Plex Sans', 'sample': 'Aa'},
  {'key': 'IBM Plex Serif', 'label': 'IBM Plex Serif', 'sample': 'Aa'},
  {'key': 'Inconsolata', 'label': 'Inconsolata', 'sample': 'Aa'},
  {'key': 'Josefin Sans', 'label': 'Josefin Sans', 'sample': 'Aa'},
  {'key': 'Karla', 'label': 'Karla', 'sample': 'Aa'},
  {'key': 'Libre Baskerville', 'label': 'Libre Baskerville', 'sample': 'Aa'},
  {'key': 'Manrope', 'label': 'Manrope', 'sample': 'Aa'},
  {'key': 'Mulish', 'label': 'Mulish', 'sample': 'Aa'},
  {'key': 'Noto Sans', 'label': 'Noto Sans', 'sample': 'Aa'},
  {'key': 'Noto Serif', 'label': 'Noto Serif', 'sample': 'Aa'},
  {'key': 'Oswald', 'label': 'Oswald', 'sample': 'Aa'},
  {'key': 'Outfit', 'label': 'Outfit', 'sample': 'Aa'},
  {'key': 'Overpass', 'label': 'Overpass', 'sample': 'Aa'},
  {'key': 'PT Sans', 'label': 'PT Sans', 'sample': 'Aa'},
  {'key': 'PT Serif', 'label': 'PT Serif', 'sample': 'Aa'},
  {'key': 'Quicksand', 'label': 'Quicksand', 'sample': 'Aa'},
  {'key': 'Raleway', 'label': 'Raleway', 'sample': 'Aa'},
  {'key': 'Roboto Slab', 'label': 'Roboto Slab', 'sample': 'Aa'},
  {'key': 'Rubik', 'label': 'Rubik', 'sample': 'Aa'},
  {'key': 'Space Grotesk', 'label': 'Space Grotesk', 'sample': 'Aa'},
  {'key': 'Ubuntu', 'label': 'Ubuntu', 'sample': 'Aa'},
  {'key': 'Work Sans', 'label': 'Work Sans', 'sample': 'Aa'},
  {'key': 'Zilla Slab', 'label': 'Zilla Slab', 'sample': 'Aa'},
];

final List<Map<String, String>> noteFontOptions = _buildFontOptions();

List<Map<String, String>> _buildFontOptions() {
  final options = List<Map<String, String>>.from(_featuredFontOptions);
  final existingFamilies = options.map((option) => option['key']).toSet();
  final googleFamilies = GoogleFontsLite.fontsMap.keys.toList()..sort();
  for (final family in googleFamilies) {
    if (existingFamilies.add(family)) {
      options.add({'key': family, 'label': family, 'sample': 'Aa'});
    }
  }
  return options;
}

TextStyle noteStyleForFont(String key, {TextStyle? base}) {
  switch (key) {
    case 'serif':
      return (base ?? const TextStyle()).copyWith(fontFamily: 'Georgia');
    case 'monospace':
      return (base ?? const TextStyle()).copyWith(fontFamily: 'RobotoMono');
    case 'cursive':
      return (base ?? const TextStyle()).copyWith(fontFamily: 'DancingScript');
    case 'rounded':
      return GoogleFontsLite.getFont('Nunito', textStyle: base);
    case 'default':
      return base ?? const TextStyle();
    default:
      return GoogleFontsLite.getFont(key, textStyle: base);
  }
}

Future<String?> showNoteFontPicker(BuildContext context, String initialFont) {
  final searchController = TextEditingController();
  var temporaryFont = initialFont;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => MatTransparentSheet(
      radius: 20,
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          final query = searchController.text.trim().toLowerCase();
          final options = noteFontOptions
              .where((option) => option['label']!.toLowerCase().contains(query))
              .toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                12 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.78,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Yazı tipi seç',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: searchController,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Fontlarda ara',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Örnek metin: Güzel bir gün, yeni bir not.',
                        style: noteStyleForFont(
                          temporaryFont,
                          base: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: options.length,
                        itemBuilder: (context, index) {
                          final option = options[index];
                          final key = option['key']!;
                          final selected = temporaryFont == key;
                          return ListTile(
                            dense: true,
                            title: Text(
                              option['label']!,
                              style: noteStyleForFont(
                                key,
                                base: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            trailing: selected
                                ? Icon(
                                    Icons.check_circle,
                                    color: Theme.of(ctx).colorScheme.primary,
                                  )
                                : null,
                            onTap: () => setSheetState(() {
                              temporaryFont = key;
                            }),
                          );
                        },
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Vazgeç'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, temporaryFont),
                          child: const Text('Uygula'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  ).whenComplete(searchController.dispose);
}
