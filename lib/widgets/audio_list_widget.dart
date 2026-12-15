import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../features/notes/data/datasources/local/note_file_storage.dart';
import '../models/note.dart';
import 'rename_item_dialog.dart';
import 'selection_indicator.dart';
import 'ai_indexed_badge.dart';
import 'ai_glow_border.dart';
import 'glass_popup_menu.dart';

class AudioListWidget extends StatefulWidget {
  final List<AudioItem> audios;
  final Function(int index) onDelete;
  final Function(int index, String newName) onRename;
  final Function(int index)? onTransfer;
  final Function(int index)? onShare;
  final Color? accentColor;
  final bool selectionMode;
  final Set<String> selectedIds;
  final ValueChanged<int>? onItemLongPress;
  final ValueChanged<int>? onSelectionTap;
  final ValueChanged<int>? onAiAction;
  final ValueChanged<int>? onAiReanalyze;
  final Set<String> aiIndexedIds;

  /// AI isteği şu anda bu öğeler için çalışıyor; kenarlarında ışık döner.
  final Set<String> aiBusyIds;

  const AudioListWidget({
    super.key,
    required this.audios,
    required this.onDelete,
    required this.onRename,
    this.onTransfer,
    this.onShare,
    this.accentColor,
    this.selectionMode = false,
    this.selectedIds = const {},
    this.onItemLongPress,
    this.onSelectionTap,
    this.onAiAction,
    this.onAiReanalyze,
    this.aiIndexedIds = const {},
    this.aiBusyIds = const {},
  });

  @override
  State<AudioListWidget> createState() => _AudioListWidgetState();
}

class _AudioListWidgetState extends State<AudioListWidget> {
  late AudioPlayer _audioPlayer;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  String? _currentlyPlayingId;
  PlayerState _playerState = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();

    _subscriptions.addAll([
      _audioPlayer.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _playerState = state);
      }),
      _audioPlayer.onDurationChanged.listen((d) {
        if (mounted) setState(() => _duration = d);
      }),
      _audioPlayer.onPositionChanged.listen((p) {
        if (mounted) setState(() => _position = p);
      }),
      _audioPlayer.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _playerState = PlayerState.stopped;
            _position = Duration.zero;
            _currentlyPlayingId = null;
          });
        }
      }),
    ]);
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playPause(AudioItem audio) async {
    if (_currentlyPlayingId == audio.id &&
        _playerState == PlayerState.playing) {
      await _audioPlayer.pause();
    } else if (_currentlyPlayingId == audio.id &&
        _playerState == PlayerState.paused) {
      await _audioPlayer.resume();
    } else {
      await _audioPlayer.stop();
      try {
        setState(() {
          _currentlyPlayingId = audio.id;
          _position = Duration.zero;
          if (audio.durationSeconds > 0) {
            _duration = Duration(seconds: audio.durationSeconds);
          }
        });
        if (kIsWeb) {
          await _audioPlayer.play(
            BytesSource(await NoteFileStorage.readBytes(audio.filePath)),
          );
        } else if (audio.filePath.isNotEmpty) {
          await _audioPlayer.play(DeviceFileSource(audio.filePath));
        } else {
          throw StateError('Ses dosyasının yerel yolu bulunamadı.');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Ses çalınamadı: $e')));
        }
      }
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _showRenameDialog(int index, AudioItem audio) async {
    final newName = await showRenameItemDialog(
      context: context,
      title: 'Yeniden Adlandır',
      labelText: 'Ses Adı',
      initialValue: audio.name,
    );
    if (newName != null && mounted) {
      widget.onRename(index, newName);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.audios.isEmpty) return const SizedBox.shrink();

    final color = widget.accentColor ?? Theme.of(context).colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.graphic_eq_rounded, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              'Ses Kayıtları & Müzikler (${widget.audios.length})',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
        ],
        ),
        const SizedBox(height: 8),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.audios.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final audio = widget.audios[index];
            final isSelected = widget.selectedIds.contains(audio.id);
            final aiBusy = widget.aiBusyIds.contains(audio.id);
            final isCurrent = _currentlyPlayingId == audio.id;
            final isPlaying = isCurrent && _playerState == PlayerState.playing;

            final displayDuration = isCurrent
                ? _duration
                : Duration(seconds: audio.durationSeconds);
            final displayPosition = isCurrent ? _position : Duration.zero;

            return GestureDetector(
              onLongPress: widget.onItemLongPress == null
                  ? null
                  : () => widget.onItemLongPress!(index),
              onTap: widget.selectionMode
                  ? () => widget.onSelectionTap?.call(index)
                  : null,
              child: AiGlowBorder(
                busy: aiBusy,
                borderRadius: 14,
                child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? color.withValues(alpha: 0.1)
                      : isCurrent
                      ? color.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? color
                        : isCurrent
                        ? color.withValues(alpha: 0.4)
                        : Theme.of(context).colorScheme.outlineVariant
                              .withValues(alpha: 0.6),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        // Play / Pause Butonu
                        InkWell(
                          onTap: widget.selectionMode
                              ? null
                              : () => _playPause(audio),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Başlık & İkon
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    audio.isExternalFile
                                        ? Icons.music_note_rounded
                                        : Icons.mic_rounded,
                                    size: 14,
                                    color: color,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      audio.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  if (widget.aiIndexedIds.contains(audio.id) ||
                                      aiBusy)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 5),
                                      child: AiIndexedBadge(
                                        compact: true,
                                        busy: aiBusy,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isCurrent
                                    ? '${_formatDuration(displayPosition)} / ${_formatDuration(displayDuration)}'
                                    : (audio.durationSeconds > 0
                                          ? _formatDuration(
                                              Duration(
                                                seconds: audio.durationSeconds,
                                              ),
                                            )
                                          : (audio.isExternalFile
                                                ? 'Ses Dosyası'
                                                : 'Ses Kaydı')),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Menü (⋮)
                        if (widget.selectionMode)
                          SelectionIndicator(
                            isSelected: isSelected,
                            accentColor: color,
                          )
                        else
                          GlassPopupMenuButton<String>(
                            icon: Icon(
                              Icons.more_vert,
                              size: 20,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            onSelected: (val) async {
                              if (val == 'rename') {
                                _showRenameDialog(index, audio);
                              } else if (val == 'transfer') {
                                widget.onTransfer?.call(index);
                              } else if (val == 'share') {
                                widget.onShare?.call(index);
                              } else if (val == 'ai') {
                                widget.onAiAction?.call(index);
                              } else if (val == 'ai_reanalyze') {
                                widget.onAiReanalyze?.call(index);
                              } else if (val == 'delete') {
                                if (isCurrent) await _audioPlayer.stop();
                                widget.onDelete(index);
                              }
                            },
                            itemBuilder: (ctx) => [
                              const PopupMenuItem(
                                value: 'rename',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 18),
                                    SizedBox(width: 8),
                                    Text('Yeniden Adlandır'),
                                  ],
                                ),
                              ),
                              if (widget.onShare != null)
                                const PopupMenuItem(
                                  value: 'share',
                                  child: Row(
                                    children: [
                                      Icon(Icons.share_outlined, size: 18),
                                      SizedBox(width: 8),
                                      Text('Paylaş'),
                                    ],
                                  ),
                                ),
                              if (widget.onTransfer != null)
                                const PopupMenuItem(
                                  value: 'transfer',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.drive_file_move_outlined,
                                        size: 18,
                                      ),
                                      SizedBox(width: 8),
                                      Text('Başka Nota Kopyala / Taşı'),
                                    ],
                                  ),
                              ),
                                                            if (widget.onAiAction != null)
                                PopupMenuItem(
                                  value: 'ai',
                                  child: Row(
                                    children: [
                                      Icon(widget.aiIndexedIds.contains(audio.id) ? Icons.auto_awesome : Icons.auto_awesome_outlined, size: 18),
                                      SizedBox(width: 8),
                                      Text(widget.aiIndexedIds.contains(audio.id) ? 'AI sonucunu göster' : 'AI ile incele'),
                                    ],
                                  ),
                                ),
                              if (widget.onAiReanalyze != null && widget.aiIndexedIds.contains(audio.id))
                                const PopupMenuItem(
                                  value: 'ai_reanalyze',
                                  child: Row(
                                    children: [
                                      Icon(Icons.refresh_rounded, size: 18),
                                      SizedBox(width: 8),
                                      Text('AI ile yeniden incele'),
                                    ],
                                  ),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: Colors.redAccent,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Sil',
                                      style: TextStyle(color: Colors.redAccent),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),

                    // Oynatılıyorsa İlerleme Çubuğu
                    if (isCurrent)
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 10,
                          ),
                          activeTrackColor: color,
                          thumbColor: color,
                          inactiveTrackColor: color.withValues(alpha: 0.2),
                        ),
                        child: Slider(
                          value: _duration.inMilliseconds > 0
                              ? (_position.inMilliseconds /
                                        _duration.inMilliseconds)
                                    .clamp(0.0, 1.0)
                              : 0.0,
                          onChanged: (val) {
                            final newPos = Duration(
                              milliseconds: (val * _duration.inMilliseconds)
                                  .round(),
                            );
                            _audioPlayer.seek(newPos);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              ),
            );
          },
        ),
      ],
    );
  }
}
