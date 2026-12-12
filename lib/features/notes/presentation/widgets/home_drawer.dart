import 'package:material_ui/material_ui.dart';

class HomeDrawer extends StatelessWidget {
  const HomeDrawer({
    super.key,
    required this.activeNoteCount,
    required this.archivedNoteCount,
    required this.useUniformListCardHeight,
    required this.onOpenArchive,
    required this.onOpenAiSettings,
    required this.onOpenThemeSettings,
    required this.onOpenSearchAppearance,
    required this.onOpenAppBackgroundSettings,
    required this.onOpenBarAppearanceSettings,
    required this.onToggleUniformListCardHeight,
    required this.onOpenSecuritySettings,
    required this.onExportBackup,
    required this.onImportBackup,
    required this.onExportSqliteDatabase,
  });

  final int activeNoteCount;
  final int archivedNoteCount;
  final bool useUniformListCardHeight;
  final VoidCallback onOpenArchive;
  final VoidCallback onOpenAiSettings;
  final VoidCallback onOpenThemeSettings;
  final VoidCallback onOpenSearchAppearance;
  final VoidCallback onOpenAppBackgroundSettings;
  final VoidCallback onOpenBarAppearanceSettings;
  final VoidCallback onToggleUniformListCardHeight;
  final VoidCallback onOpenSecuritySettings;
  final VoidCallback onExportBackup;
  final VoidCallback onImportBackup;
  final VoidCallback onExportSqliteDatabase;

  void _selectAndClose(BuildContext context, VoidCallback action) {
    Navigator.pop(context);
    action();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Drawer(
      child: SafeArea(
        child: ListTileTheme(
          data: ListTileThemeData(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            horizontalTitleGap: 10,
            minLeadingWidth: 28,
            titleTextStyle: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w500,
            ),
            subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            iconColor: colorScheme.onSurfaceVariant,
          ),
          child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 4),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: colorScheme.primaryContainer,
                    child: Icon(
                      Icons.note_alt_rounded,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fotoğraflı Notlar',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$activeNoteCount not'
                          '${archivedNoteCount > 0 ? ' • $archivedNoteCount arşiv' : ''}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 12),
            _DrawerSectionHeader(title: 'Notlar ve Yapay Zeka'),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Arşiv'),
              trailing: archivedNoteCount > 0
                  ? Badge(label: Text('$archivedNoteCount'))
                  : null,
              onTap: () => _selectAndClose(context, onOpenArchive),
            ),
            ListTile(
              leading: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.amber,
              ),
              title: const Text('Yapay Zeka (AI) Arama & İndeks'),
              onTap: () => _selectAndClose(context, onOpenAiSettings),
            ),
            const Divider(height: 12),
            _DrawerSectionHeader(title: 'Görünüm'),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Tema ve renkler'),
              onTap: () => _selectAndClose(context, onOpenThemeSettings),
            ),
            ListTile(
              leading: const Icon(Icons.manage_search_rounded),
              title: const Text('Arama görünümü'),
              onTap: () => _selectAndClose(context, onOpenSearchAppearance),
            ),
            ListTile(
              leading: const Icon(Icons.wallpaper_outlined),
              title: const Text('Ana sayfa ve kilit ekranı arka planı'),
              onTap: () =>
                  _selectAndClose(context, onOpenAppBackgroundSettings),
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Alt çubuk görünümü'),
              onTap: () =>
                  _selectAndClose(context, onOpenBarAppearanceSettings),
            ),
            SwitchListTile(
              secondary: Icon(
                Icons.view_agenda_outlined,
                color: colorScheme.onSurfaceVariant,
              ),
              title: const Text('Liste kartları eşit yükseklikte'),
              value: useUniformListCardHeight,
              activeThumbColor: colorScheme.onPrimary,
              activeTrackColor: colorScheme.primary,
              inactiveThumbColor: colorScheme.onSurface,
              inactiveTrackColor: colorScheme.outlineVariant,
              trackOutlineColor: WidgetStatePropertyAll(colorScheme.outline),
              onChanged: (_) =>
                  _selectAndClose(context, onToggleUniformListCardHeight),
            ),
            const Divider(height: 12),
            _DrawerSectionHeader(title: 'Güvenlik ve Yedekleme'),
            ListTile(
              leading: const Icon(Icons.lock_outline_rounded),
              title: const Text('Güvenlik ayarları'),
              onTap: () => _selectAndClose(context, onOpenSecuritySettings),
            ),
            ListTile(
              leading: const Icon(Icons.lock_person_outlined),
              title: const Text('Şifreli yedek oluştur'),
              onTap: () => _selectAndClose(context, onExportBackup),
            ),
            ListTile(
              leading: const Icon(Icons.settings_backup_restore_rounded),
              title: const Text('Yedekten geri yükle'),
              onTap: () => _selectAndClose(context, onImportBackup),
            ),
            ListTile(
              leading: const Icon(Icons.storage_rounded),
              title: const Text('SQLite veritabanını dışa aktar'),
              onTap: () => _selectAndClose(context, onExportSqliteDatabase),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _DrawerSectionHeader extends StatelessWidget {
  const _DrawerSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
