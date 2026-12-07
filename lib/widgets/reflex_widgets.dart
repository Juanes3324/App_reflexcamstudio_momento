import 'package:flutter/material.dart';

import '../theme.dart';

class ClientMotionScope extends InheritedWidget {
  const ClientMotionScope({required super.child, super.key});

  static bool enabledOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClientMotionScope>() != null &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  bool updateShouldNotify(ClientMotionScope oldWidget) => false;
}

class ClientCardEntrance extends StatelessWidget {
  const ClientCardEntrance({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final enabled = ClientMotionScope.enabledOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: enabled ? 0 : 1, end: 1),
      duration: enabled ? const Duration(milliseconds: 260) : Duration.zero,
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: 0.9 + value * 0.1,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 5),
          child: child,
        ),
      ),
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
    super.key,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final subtitleWidget = subtitle == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(height: 1.4),
            ),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 17, 20, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow(eyebrow),
                const SizedBox(height: 7),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                ?subtitleWidget,
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = ReflexColors.orange});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        color: color,
        fontSize: 12,
        letterSpacing: 1.2,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.height = 54,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  final _pointers = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ClientMotionScope.enabledOf(context)) _pointers.clear();
  }

  @override
  Widget build(BuildContext context) {
    final motionEnabled = ClientMotionScope.enabledOf(context);
    final button = SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedContainer(
        duration:
            context.dependOnInheritedWidgetOfExactType<ClientMotionScope>() !=
                    null &&
                MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),
          boxShadow: widget.onPressed == null
              ? null
              : [
                  BoxShadow(
                    color: ReflexColors.orange.withValues(alpha: 0.24),
                    blurRadius: 18,
                    spreadRadius: 1,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: FilledButton(
          onPressed: widget.onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: ReflexColors.orange,
            foregroundColor: const Color(0xFF17120E),
            disabledBackgroundColor: ReflexColors.orange.withValues(
              alpha: 0.35,
            ),
            disabledForegroundColor: ReflexColors.text.withValues(alpha: 0.55),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.65,
                  ),
                ),
              ),
              if (widget.icon != null) ...[
                const SizedBox(width: 8),
                Icon(widget.icon, size: 19),
              ],
            ],
          ),
        ),
      ),
    );
    return Listener(
      onPointerDown: motionEnabled
          ? (event) => setState(() => _pointers.add(event.pointer))
          : null,
      onPointerUp: motionEnabled
          ? (event) => setState(() => _pointers.remove(event.pointer))
          : null,
      onPointerCancel: motionEnabled
          ? (event) => setState(() => _pointers.remove(event.pointer))
          : null,
      child: AnimatedScale(
        scale: motionEnabled && widget.onPressed != null && _pointers.isNotEmpty
            ? 0.98
            : 1,
        duration: motionEnabled
            ? const Duration(milliseconds: 120)
            : Duration.zero,
        curve: Curves.easeOut,
        child: button,
      ),
    );
  }
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor = ReflexColors.line,
    this.radius = 22,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClientCardEntrance(
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: ReflexColors.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: child,
      ),
    );
  }
}

class PhotoCover extends StatelessWidget {
  const PhotoCover({
    required this.url,
    required this.height,
    this.assetPath,
    this.borderRadius = 18,
    this.overlay,
    super.key,
  });

  final String url;
  final String? assetPath;
  final double height;
  final double borderRadius;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final overlayWidget = overlay;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: assetPath != null
                  ? AssetImage(assetPath!)
                  : NetworkImage(url),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: ReflexColors.surfaceRaised,
                alignment: Alignment.center,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.image_not_supported_outlined,
                      color: ReflexColors.muted,
                      size: 25,
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Imagen no disponible',
                      style: TextStyle(color: ReflexColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            ?overlayWidget,
          ],
        ),
      ),
    );
  }
}

class PriceLabel extends StatelessWidget {
  const PriceLabel({required this.price, super.key});

  final String price;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: 'Desde ',
            style: TextStyle(
              color: ReflexColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          TextSpan(
            text: price,
            style: const TextStyle(
              color: ReflexColors.text,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class TagPill extends StatelessWidget {
  const TagPill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF3A3028),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: ReflexColors.orangeLight,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
