import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import 'mat_transparent.dart';

/// Uygulama genelindeki menüler için buzlu cam (frosted glass) görünümlü
/// açılır menü düğmesi.
///
/// Flutter'ın [PopupMenuButton]'ı menü yüzeyini özelleştirmeye izin vermediği
/// için menü, [MatGlassPanel] içinde konumlandırılmış bir rota olarak açılır.
/// Kullanım API'si [PopupMenuButton] ile aynıdır: [itemBuilder], [onSelected],
/// [icon], [tooltip]…
class GlassPopupMenuButton<T> extends StatelessWidget {
  const GlassPopupMenuButton({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.onCanceled,
    this.icon,
    this.child,
    this.tooltip,
    this.padding,
    this.iconSize,
    this.enabled = true,
    this.radius = 16,
    this.shape,
    this.clipBehavior = Clip.none,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final PopupMenuCanceled? onCanceled;
  final Widget? icon;
  final Widget? child;
  final String? tooltip;
  final EdgeInsetsGeometry? padding;
  final double? iconSize;
  final bool enabled;
  final double radius;

  /// [PopupMenuButton] uyumluluğu: köşe yarıçapı verilmişse menüde kullanılır.
  final ShapeBorder? shape;

  /// [PopupMenuButton] uyumluluğu; cam panel her zaman kendi köşelerinden
  /// kırpıldığı için yalnızca API uyumu amacıyla tutulur.
  final Clip clipBehavior;

  double get _effectiveRadius {
    final shape = this.shape;
    if (shape is RoundedRectangleBorder) {
      final borderRadius = shape.borderRadius;
      if (borderRadius is BorderRadius) return borderRadius.topLeft.x;
    }
    return radius;
  }

  Future<void> _showMenu(BuildContext context) async {
    final RenderBox button = context.findRenderObject()! as RenderBox;
    final NavigatorState navigator = Navigator.of(context);
    final RenderBox overlay =
        navigator.overlay!.context.findRenderObject()! as RenderBox;
    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset.zero, ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );
    final value = await showGlassPopupMenu<T>(
      context: context,
      position: position,
      items: itemBuilder(context),
      radius: _effectiveRadius,
    );
    if (!context.mounted) return;
    if (value == null) {
      onCanceled?.call();
    } else {
      onSelected?.call(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (child != null) {
      return Tooltip(
        message: tooltip ?? MaterialLocalizations.of(context).showMenuTooltip,
        child: InkWell(
          onTap: enabled ? () => _showMenu(context) : null,
          canRequestFocus: enabled,
          borderRadius: BorderRadius.circular(radius),
          child: child,
        ),
      );
    }

    final IconThemeData iconTheme = IconTheme.of(context);
    final PopupMenuThemeData popupMenuTheme = PopupMenuTheme.of(context);
    return IconButton(
      icon: icon ?? Icon(Icons.adaptive.more),
      padding: padding,
      iconSize: iconSize ?? popupMenuTheme.iconSize ?? iconTheme.size,
      tooltip: tooltip ?? MaterialLocalizations.of(context).showMenuTooltip,
      onPressed: enabled ? () => _showMenu(context) : null,
    );
  }
}

/// [showMenu]'nün buzlu cam yüzeyli sürümü.
///
/// Menü, [position] ile verilen düğme dikdörtgeninin altında açılır; ekrana
/// sığmazsa yukarı kaydırılır ve kenarlardan 8 px içeride tutulur.
Future<T?> showGlassPopupMenu<T>({
  required BuildContext context,
  required RelativeRect position,
  required List<PopupMenuEntry<T>> items,
  double radius = 16,
  bool useRootNavigator = false,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final MediaQueryData media = MediaQuery.of(context);
  final String barrierLabel = MaterialLocalizations.of(context)
      .menuDismissLabel;

  return navigator.push<T>(
    _GlassPopupRoute<T>(
      position: position,
      items: items,
      radius: radius,
      barrierLabel: barrierLabel,
      padding: media.padding,
      textDirection: Directionality.of(context),
    ),
  );
}

class _GlassPopupRoute<T> extends PopupRoute<T> {
  _GlassPopupRoute({
    required this.position,
    required this.items,
    required this.radius,
    required this.barrierLabel,
    required this.padding,
    required this.textDirection,
  });

  final RelativeRect position;
  final List<PopupMenuEntry<T>> items;
  final double radius;
  final EdgeInsets padding;
  final TextDirection textDirection;

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return CustomSingleChildLayout(
      delegate: _GlassPopupLayout(
        position: position,
        textDirection: textDirection,
        padding: padding,
      ),
      child: FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          alignment: Alignment.topRight,
          child: Semantics(
            // Menü öğeleri (PopupMenuItem) erişilebilirlikte bir menüye
            // bağlı olmak zorundadır; özel rota kullandığımız için bu rolü
            // açıkça veriyoruz. Aksi halde semantik ağacında "menu item"
            // öğeleri menüsüz kalır.
            role: SemanticsRole.menu,
            scopesRoute: true,
            explicitChildNodes: true,
            child: MatGlassPanel(
              radius: radius,
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Material(
                type: MaterialType.transparency,
                child: SingleChildScrollView(
                  child: IntrinsicWidth(
                    stepWidth: 56,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 180,
                        maxWidth: 320,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: items,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassPopupLayout extends SingleChildLayoutDelegate {
  _GlassPopupLayout({
    required this.position,
    required this.textDirection,
    required this.padding,
  });

  static const double _screenPadding = 8;

  final RelativeRect position;
  final TextDirection textDirection;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(constraints.biggest)
        .deflate(const EdgeInsets.all(_screenPadding) + padding);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double x;
    if (position.left > position.right) {
      // Düğme sağ kenara daha yakın: sağ kenarları hizala, sola doğru büyü.
      x = size.width - position.right - childSize.width;
    } else if (position.left < position.right) {
      x = position.left;
    } else {
      x = switch (textDirection) {
        TextDirection.rtl => size.width - position.right - childSize.width,
        TextDirection.ltr => position.left,
      };
    }

    final double buttonTop = position.top;
    final double buttonBottom = size.height - position.bottom;
    double y = buttonBottom + 2;
    // Altında yer yoksa düğmenin üstüne aç.
    if (y + childSize.height > size.height - _screenPadding - padding.bottom) {
      final double above = buttonTop - 2 - childSize.height;
      y = above >= _screenPadding + padding.top
          ? above
          : size.height - childSize.height - _screenPadding - padding.bottom;
    }

    x = math.max(
      _screenPadding + padding.left,
      math.min(
        x,
        size.width - childSize.width - _screenPadding - padding.right,
      ),
    );
    y = math.max(
      _screenPadding + padding.top,
      math.min(
        y,
        size.height - childSize.height - _screenPadding - padding.bottom,
      ),
    );
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_GlassPopupLayout oldDelegate) =>
      position != oldDelegate.position ||
      textDirection != oldDelegate.textDirection ||
      padding != oldDelegate.padding;
}
