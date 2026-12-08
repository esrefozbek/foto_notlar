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
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: colorScheme.primaryContainer,
                    child: Icon(
                      Icons.note_alt_rounded,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fotoğraflı Notlar',
                          style: theme.textTheme.titleMedium?.copyWith(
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
            const Divider(height: 16),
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
            const Divider(height: 16),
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
              title: const Text('Üst ve alt çubuk görünümü'),
              onTap: () =>
                  _selectAndClose(context, onOpenBarAppearanceSettings),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.view_agenda_outlined),
              title: const Text('Liste kartları eşit yükseklikte'),
              value: useUniformListCardHeight,
              onChanged: (_) =>
                  _selectAndClose(context, onToggleUniformListCardHeight),
            ),
            const Divider(height: 16),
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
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
