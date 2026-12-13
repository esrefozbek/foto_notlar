import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../services/glass_settings_controller.dart';

/// Uygulama genelindeki "mat şeffaf" (buzlu cam) görünümü.
///
/// Ana sayfadaki diyalog ve alt menülerle aynı dili kullanır:
/// `BackdropFilter` bulanıklığı + yarı saydam yüzey + ince beyaz kenar.
class MatGlass {
  const MatGlass._();

  static const double blurSigma = 15;
  static const double dialogRadius = 24;
  static const double sheetRadius = 24;

  /// Diyaloglar için yarı saydam yüzey rengi.
  static Color dialogColor(BuildContext context, {double? opacity}) {
    final theme = Theme.of(context);
    return theme.colorScheme.surface.withValues(
      alpha: opacity ?? GlassSettingsController.instance.dialogOpacity,
    );
  }

  /// Alt menüler için yarı saydam yüzey rengi.
  static Color sheetColor(BuildContext context, {double? opacity}) {
    return Theme.of(context).cardColor.withValues(
      alpha: opacity ?? GlassSettingsController.instance.sheetOpacity,
    );
  }

  static BorderRadius radius(double value) => BorderRadius.circular(value);

  static Border border({double opacity = 0.18}) =>
      Border.all(color: Colors.white.withValues(alpha: opacity));

  /// Standart panel süslemesi.
  static BoxDecoration decoration(
    BuildContext context, {
    double radius = MatGlass.dialogRadius,
    double? opacity,
    Color? color,
  }) {
    return BoxDecoration(
      color: color ?? dialogColor(context, opacity: opacity),
      borderRadius: MatGlass.radius(radius),
      border: border(),
    );
  }
}

/// İçeriği buzlu cam panel içine alan temel bileşen.
class MatGlassPanel extends StatelessWidget {
  const MatGlassPanel({
    super.key,
    required this.child,
    this.radius = MatGlass.dialogRadius,
    this.opacity,
    this.blurSigma = MatGlass.blurSigma,
    this.padding = EdgeInsets.zero,
    this.width,
    this.height,
    this.color,
    this.showBorder = true,
  });

  final Widget child;
  final double radius;
  final double? opacity;
  final double blurSigma;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;
  final Color? color;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    // Saydamlık slider'ları değiştiğinde açık cam yüzeyler canlı güncellenir.
    return ListenableBuilder(
      listenable: GlassSettingsController.instance,
      builder: (context, _) {
        final resolvedOpacity =
            opacity ?? GlassSettingsController.instance.panelOpacity;
        return ClipRRect(
          borderRadius: MatGlass.radius(radius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
            child: Container(
              width: width,
              height: height,
              padding: padding,
              decoration: BoxDecoration(
                color:
                    color ??
                    Theme.of(context).colorScheme.surface
                        .withValues(alpha: resolvedOpacity),
                borderRadius: MatGlass.radius(radius),
                border: showBorder ? MatGlass.border() : null,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// [AlertDialog]'un mat şeffaf sürümü.
///
/// Kullanımı AlertDialog ile aynıdır; yalnızca arka planı buzlu cam olur.
class MatTransparentAlertDialog extends StatelessWidget {
  const MatTransparentAlertDialog({
    super.key,
    this.title,
    this.titlePadding,
    this.content,
    this.contentPadding,
    this.actions,
    this.actionsPadding,
    this.actionsAlignment,
    this.icon,
    this.iconColor,
    this.scrollable = false,
    this.insetPadding,
    this.opacity,
    this.radius = 28,
  });

  final Widget? title;
  final EdgeInsetsGeometry? titlePadding;
  final Widget? content;
  final EdgeInsetsGeometry? contentPadding;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? actionsPadding;
  final MainAxisAlignment? actionsAlignment;
  final Widget? icon;
  final Color? iconColor;
  final bool scrollable;
  final EdgeInsets? insetPadding;
  final double? opacity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding:
          insetPadding ??
          const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: MatGlassPanel(
        radius: radius,
        opacity: opacity ?? GlassSettingsController.instance.dialogOpacity,
        child: AlertDialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
          title: title,
          titlePadding: titlePadding,
          content: content,
          contentPadding: contentPadding,
          actions: actions,
          actionsPadding: actionsPadding,
          actionsAlignment: actionsAlignment ?? MainAxisAlignment.end,
          icon: icon,
          iconColor: iconColor,
          scrollable: scrollable,
          insetPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

/// [SimpleDialog]'un mat şeffaf sürümü.
class MatTransparentSimpleDialog extends StatelessWidget {
  const MatTransparentSimpleDialog({
    super.key,
    this.title,
    this.titlePadding,
    this.children,
    this.contentPadding,
    this.alignment,
    this.opacity,
    this.radius = 28,
  });

  final Widget? title;
  final EdgeInsetsGeometry? titlePadding;
  final List<Widget>? children;
  final EdgeInsetsGeometry? contentPadding;
  final AlignmentGeometry? alignment;
  final double? opacity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: MatGlassPanel(
        radius: radius,
        opacity: opacity ?? GlassSettingsController.instance.dialogOpacity,
        child: SimpleDialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
          insetPadding: EdgeInsets.zero,
          title: title,
          titlePadding:
              titlePadding ?? const EdgeInsets.fromLTRB(24, 24, 24, 0),
          contentPadding:
              contentPadding ?? const EdgeInsets.fromLTRB(0, 12, 0, 16),
          alignment: alignment,
          children: children,
        ),
      ),
    );
  }
}

/// Alt menülerin mat şeffaf kabuğu.
class MatTransparentSheet extends StatelessWidget {
  const MatTransparentSheet({
    super.key,
    required this.child,
    this.opacity,
    this.radius = MatGlass.sheetRadius,
    this.blurSigma = MatGlass.blurSigma,
  });

  final Widget child;
  final double? opacity;
  final double radius;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GlassSettingsController.instance,
      builder: (context, _) => ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Material(
            color: MatGlass.sheetColor(context, opacity: opacity),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// `showModalBottomSheet` için hazır mat şeffaf kabuk.
Future<T?> showMatTransparentSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double? opacity,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useSafeArea = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    elevation: 0,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useSafeArea: useSafeArea,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(MatGlass.sheetRadius),
      ),
    ),
    builder: (sheetContext) =>
        MatTransparentSheet(opacity: opacity, child: builder(sheetContext)),
  );
}
