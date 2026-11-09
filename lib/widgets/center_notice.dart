import 'package:flutter/material.dart';

/// Navigator key for the app, so notices can be shown even when the widget
/// that triggered them (e.g. a closed bottom sheet) is no longer on screen.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

OverlayEntry? _currentNotice;

/// Shows a short message as a rounded box in the centre of the screen,
/// replacing the bottom SnackBar. Takes the same [SnackBar] the app already
/// builds and uses its content, background colour and duration. Only one
/// notice is shown at a time; tap it to dismiss early.
void showCenterNotice(BuildContext context, SnackBar snackBar) {
  final overlay = appNavigatorKey.currentState?.overlay ??
      (context.mounted ? Overlay.maybeOf(context, rootOverlay: true) : null);
  if (overlay == null) return;

  _currentNotice?.remove();
  _currentNotice = null;

  // SnackBars default to 4 s; a centred box reads faster, so cap the default.
  final duration = snackBar.duration == const Duration(milliseconds: 4000)
      ? const Duration(milliseconds: 2600)
      : snackBar.duration;

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _CenterNotice(
      content: snackBar.content,
      background: snackBar.backgroundColor,
      duration: duration,
      onDone: () {
        if (_currentNotice == entry) _currentNotice = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _currentNotice = entry;
  overlay.insert(entry);
}

class _CenterNotice extends StatefulWidget {
  const _CenterNotice({
    required this.content,
    required this.background,
    required this.duration,
    required this.onDone,
  });

  final Widget content;
  final Color? background;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_CenterNotice> createState() => _CenterNoticeState();
}

class _CenterNoticeState extends State<_CenterNotice> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 160),
  );
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _anim.forward();
    Future.delayed(widget.duration, _close);
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    await _anim.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  // Icon that matches the colour the caller chose (red = error, green = success).
  IconData get _icon {
    final c = widget.background;
    if (c == null) return Icons.info_outline_rounded;
    final hsl = HSLColor.fromColor(c);
    if (hsl.saturation > 0.3 && (hsl.hue < 20 || hsl.hue > 340)) return Icons.error_outline_rounded;
    if (hsl.saturation > 0.3 && hsl.hue > 90 && hsl.hue < 170) return Icons.check_circle_outline_rounded;
    if (hsl.saturation > 0.3 && hsl.hue >= 20 && hsl.hue < 60) return Icons.warning_amber_rounded;
    return Icons.info_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.background ?? const Color(0xFF1E293B);
    final curved = CurvedAnimation(parent: _anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);

    // Only the box takes taps; the rest of the screen stays usable.
    return Positioned.fill(
      child: Center(
          child: FadeTransition(
            opacity: _anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1).animate(curved),
              child: GestureDetector(
                onTap: _close,
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    margin: const EdgeInsets.symmetric(horizontal: 32),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 8)),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_icon, color: Colors.white, size: 30),
                        const SizedBox(height: 10),
                        DefaultTextStyle(
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                          child: widget.content,
                        ),
                      ],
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
