import 'package:flutter/material.dart';

import '../l10n/app_lang.dart';

/// Opens [image] full screen: pinch or double-tap to zoom, drag to look
/// around, tap X (or back) to close. [heroTag] animates it from the
/// thumbnail that was tapped.
void showPhotoViewer(BuildContext context, ImageProvider image, {String? title, Object? heroTag}) {
  Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => _PhotoViewer(image: image, title: title, heroTag: heroTag),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
  ));
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.image, this.title, this.heroTag});

  final ImageProvider image;
  final String? title;
  final Object? heroTag;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final AnimationController _zoom = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => _transform.value = _zoomAnimation!.value);
  Animation<Matrix4>? _zoomAnimation;
  TapDownDetails? _doubleTap;

  static const _doubleTapScale = 2.5;

  @override
  void dispose() {
    _zoom.dispose();
    _transform.dispose();
    super.dispose();
  }

  // Double-tap: zoom in on the tapped spot, or back out if already zoomed.
  void _onDoubleTap() {
    final zoomedIn = _transform.value.getMaxScaleOnAxis() > 1.01;
    final Matrix4 end;
    if (zoomedIn) {
      end = Matrix4.identity();
    } else {
      final p = _doubleTap?.localPosition ?? Offset.zero;
      end = Matrix4.identity()
        ..translateByDouble(-p.dx * (_doubleTapScale - 1), -p.dy * (_doubleTapScale - 1), 0, 1)
        ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
    _zoomAnimation = Matrix4Tween(begin: _transform.value, end: end)
        .animate(CurvedAnimation(parent: _zoom, curve: Curves.easeOut));
    _zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    Widget photo = Image(
      image: widget.image,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Text(tr('Could not load the photo.'), style: const TextStyle(color: Colors.white70)),
    );
    if (widget.heroTag != null) photo = Hero(tag: widget.heroTag!, child: photo);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: (d) => _doubleTap = d,
              onDoubleTap: _onDoubleTap,
              child: InteractiveViewer(
                transformationController: _transform,
                minScale: 1,
                maxScale: 5,
                child: SizedBox.expand(child: Center(child: photo)),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: tr('Close'),
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  if (widget.title != null)
                    Expanded(
                      child: Text(
                        widget.title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  tr('Pinch or double-tap to zoom'),
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
