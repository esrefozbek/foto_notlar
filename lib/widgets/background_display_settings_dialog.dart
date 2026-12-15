import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../services/app_background_service.dart';
import '../services/glass_settings_controller.dart';
import 'app_background_image_layer.dart';

class BackgroundDisplaySettingsDialog extends StatefulWidget {
  const BackgroundDisplaySettingsDialog({
    super.key,
    required this.imagePath,
    required this.isLockScreen,
    required this.initialSettings,
    this.title,
  });

  final String? imagePath;
  final bool isLockScreen;
  final BackgroundDisplaySettings initialSettings;
  final String? title;

  @override
  State<BackgroundDisplaySettingsDialog> createState() =>
      _BackgroundDisplaySettingsDialogState();
}

class _BackgroundDisplaySettingsDialogState
    extends State<BackgroundDisplaySettingsDialog> {
  late BackgroundDisplaySettings _settings;
  double _zoomAtGestureStart = 1;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _zoomAtGestureStart = _settings.zoom;
  }

  IconData _alignmentIcon(double x, double y) {
    if (y < 0) {
      return x < 0
          ? Icons.north_west_rounded
          : x > 0
          ? Icons.north_east_rounded
          : Icons.north_rounded;
    }
    if (y > 0) {
      return x < 0
          ? Icons.south_west_rounded
          : x > 0
          ? Icons.south_east_rounded
          : Icons.south_rounded;
    }
    return x < 0
        ? Icons.west_rounded
        : x > 0
        ? Icons.east_rounded
        : Icons.center_focus_strong_rounded;
  }

  String _alignmentLabel(double x, double y) {
    if (y < 0) {
      return x < 0
          ? 'Üst sol'
          : x > 0
          ? 'Üst sağ'
          : 'Üst orta';
    }
    if (y > 0) {
      return x < 0
          ? 'Alt sol'
          : x > 0
          ? 'Alt sağ'
          : 'Alt orta';
    }
    return x < 0
        ? 'Orta sol'
        : x > 0
        ? 'Orta sağ'
        : 'Merkez';
  }

  double _nearestGridValue(double value) => value < -0.5
      ? -1
      : value > 0.5
      ? 1
      : 0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dropdownSurface = colors.surface.withValues(
      alpha: GlassSettingsController.instance.dialogOpacity
          .clamp(0.78, 0.96)
          .toDouble(),
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            width: 380,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.84,
            ),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface.withValues(
                alpha: GlassSettingsController.instance.dialogOpacity,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title ?? (widget.isLockScreen
                        ? 'Kilit ekranı görünümü'
                        : 'Ana sayfa görünümü'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 132,
                    width: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: widget.imagePath == null
                          ? const Center(
                              child: Icon(Icons.wallpaper_outlined, size: 36),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) =>
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onScaleStart: (_) {
                                      _zoomAtGestureStart = _settings.zoom;
                                    },
                                    onScaleUpdate: (details) {
                                      final width = constraints.maxWidth;
                                      final height = constraints.maxHeight;
                                      if (width <= 0 || height <= 0) return;
                                      setState(() {
                                        _settings = _settings.copyWith(
                                          zoom:
                                              (_zoomAtGestureStart *
                                                      details.scale)
                                                  .clamp(1.0, 3.0)
                                                  .toDouble(),
                                          alignmentX:
                                              (_settings.alignmentX -
                                                      2 *
                                                          details
                                                              .focalPointDelta
                                                              .dx /
                                                          width)
                                                  .clamp(-1.0, 1.0)
                                                  .toDouble(),
                                          alignmentY:
                                              (_settings.alignmentY -
                                                      2 *
                                                          details
                                                              .focalPointDelta
                                                              .dy /
                                                          height)
                                                  .clamp(-1.0, 1.0)
                                                  .toDouble(),
                                        );
                                      });
                                    },
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: AppBackgroundImageLayer(
                                        path: widget.imagePath!,
                                        settings: _settings,
                                      ),
                                    ),
                                  ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Önizlemeyi sürükle; iki parmakla veya kaydırıcıyla yakınlaştır.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Görsel opaklığı: ${(_settings.opacity * 100).round()}%',
                  ),
                  Slider(
                    value: _settings.opacity.clamp(0.0, 1.0).toDouble(),
                    min: 0,
                    max: 1,
                    divisions: 20,
                    label: '${(_settings.opacity * 100).round()}%',
                    onChanged: (value) => setState(
                      () => _settings = _settings.copyWith(opacity: value),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Görselin ekrana yerleşimi'),
                  DropdownButton<String>(
                    value: _settings.fit,
                    isExpanded: true,
                    dropdownColor: dropdownSurface,
                    borderRadius: BorderRadius.circular(16),
                    menuMaxHeight: 220,
                    elevation: 0,
                    items: const [
                      DropdownMenuItem(
                        value: 'cover',
                        child: Text('Ekranı kapla, gerekirse kırp'),
                      ),
                      DropdownMenuItem(
                        value: 'contain',
                        child: Text('Tamamını göster, ortala'),
                      ),
                      DropdownMenuItem(
                        value: 'fill',
                        child: Text('Ekrana yay, esnet'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(
                          () => _settings = _settings.copyWith(fit: value),
                        );
                      }
                    },
                  ),
                  if (_settings.fit == 'contain')
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Boşlukları bulanık görselle doldur'),
                      value: _settings.blurredContainFill,
                      onChanged: (value) => setState(
                        () => _settings = _settings.copyWith(
                          blurredContainFill: value,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Odak noktası: ${_alignmentLabel(_settings.alignmentX, _settings.alignmentY)}',
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final y in const [-1.0, 0.0, 1.0])
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final x in const [-1.0, 0.0, 1.0])
                                Builder(
                                  builder: (context) {
                                    final selected =
                                        _nearestGridValue(
                                              _settings.alignmentX,
                                            ) ==
                                            x &&
                                        _nearestGridValue(
                                              _settings.alignmentY,
                                            ) ==
                                            y;
                                    return Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: IconButton(
                                        tooltip: _alignmentLabel(x, y),
                                        visualDensity: VisualDensity.compact,
                                        style: IconButton.styleFrom(
                                          fixedSize: const Size(42, 38),
                                          padding: EdgeInsets.zero,
                                          backgroundColor: selected
                                              ? colors.primaryContainer
                                              : colors.surfaceContainerHighest
                                                    .withValues(alpha: 0.45),
                                          foregroundColor: selected
                                              ? colors.onPrimaryContainer
                                              : colors.onSurfaceVariant,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                          ),
                                        ),
                                        onPressed: () => setState(
                                          () => _settings = _settings.copyWith(
                                            alignmentX: x,
                                            alignmentY: y,
                                          ),
                                        ),
                                        icon: Icon(
                                          _alignmentIcon(x, y),
                                          size: 19,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Yakınlaştırma: ${_settings.zoom.toStringAsFixed(1)}×'),
                  Slider(
                    value: _settings.zoom.clamp(1.0, 3.0).toDouble(),
                    min: 1,
                    max: 3,
                    divisions: 20,
                    label: '${_settings.zoom.toStringAsFixed(1)}×',
                    onChanged: (value) => setState(
                      () => _settings = _settings.copyWith(zoom: value),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Okunabilirlik katmanı'),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Yok'),
                        selected: _settings.overlayMode == 'none',
                        showCheckmark: false,
                        onSelected: (_) => setState(
                          () => _settings = _settings.copyWith(
                            overlayMode: 'none',
                          ),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Koyu'),
                        selected: _settings.overlayMode == 'dark',
                        showCheckmark: false,
                        onSelected: (_) => setState(
                          () => _settings = _settings.copyWith(
                            overlayMode: 'dark',
                            overlayOpacity: _settings.overlayOpacity == 0
                                ? 0.25
                                : _settings.overlayOpacity,
                          ),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Açık'),
                        selected: _settings.overlayMode == 'light',
                        showCheckmark: false,
                        onSelected: (_) => setState(
                          () => _settings = _settings.copyWith(
                            overlayMode: 'light',
                            overlayOpacity: _settings.overlayOpacity == 0
                                ? 0.25
                                : _settings.overlayOpacity,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Katman yoğunluğu: ${(_settings.overlayOpacity * 100).round()}%',
                  ),
                  Slider(
                    value: _settings.overlayOpacity.clamp(0.0, 0.55).toDouble(),
                    min: 0,
                    max: 0.55,
                    divisions: 11,
                    label: '${(_settings.overlayOpacity * 100).round()}%',
                    onChanged: _settings.overlayMode == 'none'
                        ? null
                        : (value) => setState(
                            () => _settings = _settings.copyWith(
                              overlayOpacity: value,
                            ),
                          ),
                  ),
                  Text('Arka plan bulanıklığı: ${_settings.blur.round()}'),
                  Slider(
                    value: _settings.blur.clamp(0.0, 12.0).toDouble(),
                    min: 0,
                    max: 12,
                    divisions: 12,
                    label: _settings.blur.round().toString(),
                    onChanged: (value) => setState(
                      () => _settings = _settings.copyWith(blur: value),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Vazgeç'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, _settings),
                        child: const Text('Uygula'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
