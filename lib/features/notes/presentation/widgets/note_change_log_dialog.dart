import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../widgets/mat_transparent.dart';
import '../../domain/entities/note.dart';

void showNoteChangeLogDialog(BuildContext context, List<ChangeLogEntry> logs) {
  showDialog<void>(
    context: context,
    builder: (ctx) => MatTransparentAlertDialog(
      title: Row(
        children: [
          Icon(
            Icons.history_rounded,
            color: Theme.of(ctx).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          const Text('Değişiklik Geçmişi', style: TextStyle(fontSize: 17)),
        ],
      ),
      content: SizedBox(
        width: 350,
        child: logs.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Henüz kayıtlı değişiklik yok.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                itemCount: logs.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final log = logs[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: Theme.of(ctx).colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                DateFormat(
                                  'd MMM yyyy, HH:mm',
                                  'tr_TR',
                                ).format(log.timestamp),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(ctx)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                log.description,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Kapat'),
        ),
      ],
    ),
  );
}
