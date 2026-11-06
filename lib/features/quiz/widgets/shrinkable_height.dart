import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Annonce [minHeight] comme hauteur intrinsèque de [child], quelle que soit
/// la taille que l'enfant prend ensuite.
///
/// L'écran de quiz mesure son contenu avec un [IntrinsicHeight] pour savoir
/// s'il tient sans défiler. L'image y compte pour sa taille minimale, puis
/// grandit dans la place qui reste, jusqu'à sa taille normale. Si même la
/// taille minimale ne tient pas, l'écran défile.
class ShrinkableHeight extends SingleChildRenderObjectWidget {
  const ShrinkableHeight({
    super.key,
    required this.minHeight,
    super.child,
  });

  final double minHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderShrinkableHeight(minHeight);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderShrinkableHeight).minHeight = minHeight;
  }
}

class _RenderShrinkableHeight extends RenderProxyBox {
  _RenderShrinkableHeight(this._minHeight);

  double _minHeight;

  set minHeight(double value) {
    if (value == _minHeight) return;
    _minHeight = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicHeight(double width) => _minHeight;

  @override
  double computeMaxIntrinsicHeight(double width) => _minHeight;
}
