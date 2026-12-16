import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class NoteAlarmCard extends StatelessWidget {
  const NoteAlarmCard({
    super.key,
    required this.reminderDateTime,
    required this.onEdit,
    required this.onRemove,
  });

  final DateTime reminderDateTime;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isExpired = reminderDateTime.isBefore(DateTime.now());

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isExpired
            ? Colors.grey.withValues(alpha: 0.1)
            : Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpired
              ? Colors.grey.withValues(alpha: 0.3)
              : Colors.amber.shade700.withValues(alpha: 0.4),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isExpired ? Colors.grey.shade600 : Colors.amber.shade800,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.alarm_on_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isExpired
                          ? 'Alarm Süresi Doldu'
                          : 'Alarm / Hatırlatıcı Kuruldu',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isExpired
                            ? Colors.grey.shade700
                            : Colors.amber.shade900,
                      ),
                    ),
                    if (!isExpired) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade800,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'AKTİF',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  DateFormat(
                    'd MMMM yyyy, EEEE - HH:mm',
                    'tr_TR',
                  ).format(reminderDateTime),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isExpired ? Colors.grey.shade600 : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_calendar_rounded, size: 20),
            color: isExpired ? Colors.grey : Colors.amber.shade900,
            tooltip: 'Alarmı Değiştir',
            onPressed: onEdit,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: Colors.redAccent),
            tooltip: 'Alarmı Kaldır',
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
