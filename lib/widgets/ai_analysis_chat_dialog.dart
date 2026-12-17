import 'package:material_ui/material_ui.dart';

import '../features/notes/domain/entities/note.dart';
import 'mat_transparent.dart';

typedef AiAnalysisChatSender = Future<String> Function(
  String question,
  List<AiAnalysisChatMessage> history,
);

Future<void> showAiAnalysisChatDialog(
  BuildContext context, {
  required String noteTitle,
  required AiItemAnalysis analysis,
  required AiAnalysisChatSender onSend,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) => _AiAnalysisChatDialog(
    noteTitle: noteTitle,
    analysis: analysis,
    onSend: onSend,
  ),
);

class _AiAnalysisChatDialog extends StatefulWidget {
  const _AiAnalysisChatDialog({
    required this.noteTitle,
    required this.analysis,
    required this.onSend,
  });

  final String noteTitle;
  final AiItemAnalysis analysis;
  final AiAnalysisChatSender onSend;

  @override
  State<_AiAnalysisChatDialog> createState() => _AiAnalysisChatDialogState();
}

class _AiAnalysisChatDialogState extends State<_AiAnalysisChatDialog> {
  late final TextEditingController _controller;
  late final ScrollController _scrollController;
  late final List<AiAnalysisChatMessage> _messages;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _scrollController = ScrollController();
    _messages = List<AiAnalysisChatMessage>.of(widget.analysis.chatMessages);
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = _controller.text.trim();
    if (question.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final answer = await widget.onSend(
        question,
        List.unmodifiable(_messages),
      );
      if (!mounted) return;
      setState(() {
        _messages
          ..add(
            AiAnalysisChatMessage(
              role: 'user',
              text: question,
              createdAt: DateTime.now(),
            ),
          )
          ..add(
            AiAnalysisChatMessage(
              role: 'assistant',
              text: answer,
              createdAt: DateTime.now(),
            ),
          );
        _controller.clear();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Yanıt alınamadı: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: MatGlassPanel(
        radius: 26,
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 560,
          height: 560,
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'AI sonuçlarına dön',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(
                      Icons.auto_awesome_rounded,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI ile devam et',
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          '${widget.noteTitle} • ${widget.analysis.itemName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Divider(height: 18),
              Expanded(
                child: _messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: _sending
                              ? const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircularProgressIndicator(),
                                    SizedBox(height: 12),
                                    Text('AI yanıt hazırlıyor…'),
                                  ],
                                )
                              : Text(
                                  'Bu incelemeyle ilgili merak ettiklerini sor. AI, analiz özetini ve öğe adlarını bağlam olarak kullanacak.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        itemCount: _messages.length + (_sending ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _messages.length) {
                            return const Padding(
                              padding: EdgeInsets.all(12),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            );
                          }
                          final message = _messages[index];
                          final isUser = message.role == 'user';
                          return Align(
                            alignment: isUser
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 440),
                              margin: const EdgeInsets.symmetric(vertical: 5),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (isUser
                                            ? scheme.primaryContainer
                                            : scheme.surfaceContainerHighest)
                                        .withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(17),
                                border: Border.all(
                                  color: scheme.onSurface.withValues(
                                    alpha: 0.08,
                                  ),
                                ),
                              ),
                              child: SelectableText(message.text),
                            ),
                          );
                        },
                      ),
              ),
              if (_error != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: scheme.error, fontSize: 12),
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      enabled: !_sending,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Sorunu yaz…',
                        filled: true,
                        fillColor: scheme.surface.withValues(alpha: 0.52),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(
                            color: scheme.outline.withValues(alpha: 0.25),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(
                            color: scheme.outline.withValues(alpha: 0.25),
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Gönder',
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
