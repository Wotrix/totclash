import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:prism_ui/prism_ui.dart';

/// A brand mark on its own colour: a rounded tile with the mark knocked out in
/// white, the way a launcher lists its platforms. The marks come from
/// Simple Icons (CC0); the services keep their own trademarks.
class BrandIcon extends StatelessWidget {
  const BrandIcon({
    super.key,
    required this.brand,
    required this.color,
    this.size = 40,
    this.markScale = 0.54,
    this.semanticLabel,
  });

  final String brand;

  /// The tile fill, `0xRRGGBB` as the presets declare it.
  final int color;
  final double size;
  final double markScale;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * (1 - markScale) / 2),
      decoration: ShapeDecoration(
        color: Color(0xFF000000 | color),
        shape: AppShape.all(size * 0.28),
      ),
      child: SvgPicture.asset(
        'assets/images/brands/$brand.svg',
        colorFilter: const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn),
        semanticsLabel: semanticLabel,
      ),
    );
  }
}
