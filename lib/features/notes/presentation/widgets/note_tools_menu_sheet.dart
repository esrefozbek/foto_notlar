import 'package:material_ui/material_ui.dart';

import '../../../../services/ai_service.dart';
import '../../../../widgets/ai_animation_studio.dart';
import '../../../../widgets/ai_settings_dialog.dart';
import '../../../../widgets/frosted_glass_settings_dialog.dart';
import '../../../../widgets/mat_transparent.dart';

Future<void> showNoteToolsMenuSheet({
  required BuildContext context,
  required ThemeData menuTheme,
  required int selectedColor,
  required bool isTestingAiConnection,
  required bool hasPersistedNote,
  required bool showBackButton,
  required bool hasCoverCandidates,
  required bool hasBackgroundImage,
  required int photoWidth,
  required int photoHeight,
  required VoidCallback onChoosePageFont,
  required VoidCallback onChooseTextSectionsHeaderStyle,
  required VoidCallback onChoosePageTextColor,
  required VoidCallback onOpenNoteOrderSheet,
  required VoidCallback onChooseNoteColor,
  required VoidCallback onShowBottomBarSettings,
  required VoidCallback onTestAiConnection,
  required VoidCallback onIndexNoteWithAi,
  required VoidCallback onShowChangeLog,
  required VoidCallback onToggleBackButton,
  required VoidCallback onChooseCoverThumbnail,
  required VoidCallback onShowBackgroundMenu,
  required VoidCallback onChoosePhotoSize,
}) {
  Widget sectionTitle(String title) {
    final icon = switch (title) {
      'Yazı' => Icons.text_fields_rounded,
      'Renk ve görünüm' => Icons.palette_outlined,
      'Yapay Zeka' => Icons.auto_awesome_rounded,
      'Düzen' => Icons.reorder_rounded,
      _ => Icons.tune_rounded,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 6),
      child: Row(
        children: [
          Icon(icon, size: 15, color: menuTheme.colorScheme.primary),
          const SizedBox(width: 7),
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.65,
              color: menuTheme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Divider(
              height: 1,
              color: menuTheme.colorScheme.outlineVariant.withValues(
                alpha: 0.32,
              ),
            ),
          ),
        ],
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => MatTransparentSheet(
      radius: 26,
      child: Theme(
        data: menuTheme.copyWith(
          listTileTheme: ListTileThemeData(
            iconColor: menuTheme.colorScheme.primary,
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 2, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Araçlar ve görünüm',
                        style: menuTheme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: menuTheme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              sectionTitle('Yazı'),
              ListTile(
                leading: const Icon(Icons.text_format_rounded),
                title: const Text('Sayfa yazı tipi'),
                subtitle: const Text('Tüm metinlerin yazı tipi'),
                onTap: () {
                  Navigator.pop(ctx);
                  onChoosePageFont();
                },
              ),
              ListTile(
                leading: const Icon(Icons.title_rounded),
                title: const Text('Bölüm başlığı stili'),
                subtitle: const Text('Renk ve boyut'),
                onTap: () {
                  Navigator.pop(ctx);
                  onChooseTextSectionsHeaderStyle();
                },
              ),
              ListTile(
                leading: const Icon(Icons.format_color_text_rounded),
                title: const Text('Metin rengi'),
                subtitle: const Text('Sayfadaki tüm metinler'),
                onTap: () {
                  Navigator.pop(ctx);
                  onChoosePageTextColor();
                },
              ),
              sectionTitle('Düzen'),
              ListTile(
                leading: const Icon(Icons.swap_vert_rounded),
                title: const Text('Sırala'),
                subtitle: const Text(
                  'Bölüm sırası; fotoğraf, belge, video ve seslerin kendi içindeki sırası',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  onOpenNoteOrderSheet();
                },
              ),
              sectionTitle('Renk ve görünüm'),
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: const Text('Sayfa rengi'),
                trailing: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Color(selectedColor),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: menuTheme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  onChooseNoteColor();
                },
              ),
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Alt çubuk görünümü'),
                subtitle: const Text('Saydamlık, gölge ve renk'),
                onTap: () {
                  Navigator.pop(ctx);
                  onShowBottomBarSettings();
                },
              ),
              ListTile(
                leading: const Icon(Icons.blur_on_rounded),
                title: const Text('Frosted glass sliders'),
                subtitle: const Text('Menü, diyalog ve cam saydamlığı'),
                onTap: () {
                  Navigator.pop(ctx);
                  FrostedGlassSettingsDialog.show(context);
                },
              ),
              ValueListenableBuilder<AiStatusSnapshot>(
                valueListenable: AiService.statusNotifier,
                builder: (context, status, _) {
                  final color = switch (status.status) {
                    AiStatus.ready => Colors.green,
                    AiStatus.quota => Colors.orange,
                    AiStatus.offline => Colors.redAccent,
                    AiStatus.unknown => Colors.blueGrey,
                  };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      sectionTitle('Yapay Zeka'),
                      ListTile(
                        leading: isTestingAiConnection
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: color,
                                ),
                              )
                            : Icon(Icons.circle, size: 14, color: color),
                        title: const Text('AI bağlantı durumu'),
                        subtitle: Text(
                          isTestingAiConnection
                              ? 'Bağlantı test ediliyor…'
                              : '${status.message}\nDokunarak bağlantıyı test et',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: isTestingAiConnection
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                onTestAiConnection();
                              },
                      ),
                      ListTile(
                        leading: const Icon(
                          Icons.auto_awesome_rounded,
                          color: Colors.amber,
                        ),
                        title: const Text('Bu notu AI ile indeksle'),
                        subtitle: const Text('Özet ve etiketleri yeniden üret'),
                        onTap: () {
                          Navigator.pop(ctx);
                          onIndexNoteWithAi();
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.animation_rounded),
                        title: const Text('AI animasyonu'),
                        subtitle: const Text(
                          'Çalışırken görünen ışığın stili, hızı ve rengi',
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          showAiAnimationStudio(context);
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.settings_suggest_rounded),
                        title: const Text('AI Ayarları'),
                        subtitle: const Text(
                          'Sağlayıcı, anahtar, model ve indeksleme',
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          showDialog<bool>(
                            context: context,
                            builder: (_) => const AiSettingsDialog(),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
              sectionTitle('Sayfa'),
              if (hasPersistedNote)
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('Değişiklik geçmişi'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onShowChangeLog();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.arrow_back_rounded),
                title: const Text('Geri okunu göster'),
                trailing: Icon(
                  showBackButton
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: showBackButton
                      ? menuTheme.colorScheme.primary
                      : menuTheme.colorScheme.onSurfaceVariant,
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  onToggleBackButton();
                },
              ),
              if (hasCoverCandidates)
                ListTile(
                  leading: const Icon(Icons.photo_size_select_actual_outlined),
                  title: const Text('Not kapağını seç'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onChooseCoverThumbnail();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.wallpaper_outlined),
                title: const Text('Arka plan'),
                subtitle: Text(
                  hasBackgroundImage
                      ? 'Resmi değiştir, opaklık ve hizalama'
                      : 'Resim seç, opaklık ve hizalama',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  onShowBackgroundMenu();
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_size_select_actual_outlined),
                title: const Text('Fotoğraf görünümü'),
                subtitle: Text(
                  'Boyut $photoWidth × $photoHeight px • Köşe ve gölge',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  onChoosePhotoSize();
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
