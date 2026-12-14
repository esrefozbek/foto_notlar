import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AutoLockDurationControl extends StatefulWidget {
  const AutoLockDurationControl({
    super.key,
    required this.minutes,
    required this.maxMinutes,
    required this.onSaved,
  }) : assert(maxMinutes > 0),
       assert(minutes >= 0 && minutes <= maxMinutes);

  final int minutes;
  final int maxMinutes;
  final Future<void> Function(int minutes) onSaved;

  @override
  State<AutoLockDurationControl> createState() =>
      _AutoLockDurationControlState();
}

class _AutoLockDurationControlState extends State<AutoLockDurationControl> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  late int _minutes;
  bool _isFocused = false;
  String? _errorText;
  Future<void> _saveQueue = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _minutes = widget.minutes;
    _controller = TextEditingController(text: '$_minutes');
    _focusNode = FocusNode()..addListener(_handleFocusChanged);
  }

  void _handleFocusChanged() {
    if (_isFocused != _focusNode.hasFocus) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  @override
  void didUpdateWidget(covariant AutoLockDurationControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.minutes != oldWidget.minutes && widget.minutes != _minutes) {
      _minutes = widget.minutes;
      _controller.text = '$_minutes';
      _errorText = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode
      ..removeListener(_handleFocusChanged)
      ..dispose();
    super.dispose();
  }

  void _handleTextChanged(String value) {
    final parsed = int.tryParse(value);
    if (parsed == null) {
      setState(() => _errorText = 'Süreyi tam sayı olarak girin.');
      return;
    }
    if (parsed < 0 || parsed > widget.maxMinutes) {
      setState(() => _errorText = '0 ile ${widget.maxMinutes} arasında girin.');
      return;
    }

    setState(() {
      _minutes = parsed;
      _errorText = null;
    });
  }

  void _handleSliderChanged(double value) {
    final minutes = value.round().clamp(0, widget.maxMinutes).toInt();
    setState(() {
      _minutes = minutes;
      _errorText = null;
    });

    final text = '$minutes';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _commitText() async {
    final minutes = int.tryParse(_controller.text);
    if (minutes == null || minutes < 0 || minutes > widget.maxMinutes) {
      setState(() => _errorText = '0 ile ${widget.maxMinutes} arasında girin.');
      return;
    }
    await _save(minutes);
  }

  Future<void> _save(int minutes) async {
    final operation = _saveQueue.then((_) async {
      try {
        await widget.onSaved(minutes);
        if (!mounted || _minutes != minutes) return;
        setState(() => _errorText = null);
      } catch (_) {
        if (!mounted || _minutes != minutes) return;
        setState(() => _errorText = 'Süre kaydedilemedi. Tekrar deneyin.');
      }
    });
    _saveQueue = operation;
    await operation;
  }

  String _formatDuration(int minutes) {
    if (minutes == 0) return 'Hemen';
    if (minutes < 60) return '$minutes dakika';

    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    if (remainder == 0) return '$hours saat';
    return '$hours sa $remainder dk';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Otomatik kilit süresi',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: colorScheme.surface.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _errorText != null
                  ? colorScheme.error.withValues(alpha: 0.78)
                  : _isFocused
                  ? colorScheme.primary.withValues(alpha: 0.78)
                  : colorScheme.outlineVariant.withValues(alpha: 0.42),
              width: _isFocused || _errorText != null ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  cursorColor: colorScheme.primary,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                  ),
                  onChanged: _handleTextChanged,
                  onEditingComplete: () {
                    FocusScope.of(context).unfocus();
                    unawaited(_commitText());
                  },
                  onTapOutside: (_) {
                    FocusScope.of(context).unfocus();
                    unawaited(_commitText());
                  },
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'dakika',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _errorText ??
              '0 hemen kilitler; en fazla ${widget.maxMinutes} dakika.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: _errorText == null
                ? colorScheme.onSurfaceVariant
                : colorScheme.error,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: 'Seçili süre: ${_formatDuration(_minutes)}',
          child: Text(
            'Seçili süre: ${_formatDuration(_minutes)}',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        Slider(
          min: 0,
          max: widget.maxMinutes.toDouble(),
          value: _minutes.toDouble(),
          label: _minutes == 0 ? 'Hemen' : '$_minutes dakika',
          semanticFormatterCallback: (value) => _formatDuration(value.round()),
          onChanged: _handleSliderChanged,
          onChangeEnd: (value) => unawaited(_save(value.round())),
        ),
      ],
    );
  }
}
